#include <fcitx-utils/dbus/bus.h>
#include <fcitx-utils/dbus/matchrule.h>
#include <fcitx-utils/log.h>
#include <fcitx/addonfactory.h>
#include <fcitx/addonmanager.h>
#include <fcitx/candidatelist.h>
#include <fcitx/inputcontext.h>
#include <fcitx/inputcontextmanager.h>
#include <fcitx/inputcontextproperty.h>
#include <fcitx/inputmethodengine.h>
#include <fcitx/inputpanel.h>
#include <fcitx/instance.h>
#include <systemd/sd-bus.h>

#include <cerrno>
#include <cstring>
#include <deque>
#include <functional>
#include <memory>
#include <utility>
#include <vector>

namespace {

using namespace fcitx;
using dbus::Container;
using dbus::ContainerEnd;

// PROTOCOL.md
constexpr char SERVICE[] = "io.github.aster_void.Minomo1";
constexpr char FACTORY[] = "io.github.aster_void.Minomo1.Factory";
constexpr char ENGINE[] = "io.github.aster_void.Minomo1.Engine";
constexpr char SERVICE_INTERFACE[] = "io.github.aster_void.Minomo1.Service";
constexpr char TEXT[] = "(sa{sv}sv)";
constexpr char LOOKUP_TABLE[] = "(sa{sv}uubbiavav)";

// 応答を待つ間は fcitx5 全体が止まる。CreateEngine では Minomo の起動も待つ
constexpr uint64_t TIMEOUT_US = 2'000'000;

std::string readText(dbus::Message &message) {
    std::string text;
    message >> Container(Container::Type::Variant, dbus::Signature(TEXT)) >>
        Container(Container::Type::Struct, dbus::Signature("sa{sv}sv"));
    message.skip();
    message.skip();
    message >> text;
    message.skip();
    message >> ContainerEnd() >> ContainerEnd();
    return text;
}

void writeText(dbus::Message &message, const std::string &text) {
    message << Container(Container::Type::Variant, dbus::Signature(TEXT))
            << Container(Container::Type::Struct, dbus::Signature("sa{sv}sv"))
            << "IBusText"
            << Container(Container::Type::Array, dbus::Signature("{sv}"))
            << ContainerEnd() << text
            << Container(Container::Type::Variant, dbus::Signature("s")) << ""
            << ContainerEnd() << ContainerEnd() << ContainerEnd();
}

struct LookupTable {
    std::vector<std::string> candidates;
    int pageSize;
    // 選択中の候補が無ければ -1
    int cursor;
};

LookupTable readLookupTable(dbus::Message &message) {
    uint32_t pageSize = 0;
    uint32_t cursor = 0;
    bool cursorVisible = false;
    std::vector<std::string> candidates;
    message >> Container(Container::Type::Variant,
                         dbus::Signature(LOOKUP_TABLE)) >>
        Container(Container::Type::Struct,
                  dbus::Signature("sa{sv}uubbiavav"));
    message.skip(); // "IBusLookupTable"
    message.skip(); // a{sv}
    message >> pageSize >> cursor >> cursorVisible;
    message.skip(); // 最後の候補の次は先頭か
    message.skip(); // 向き
    message >> Container(Container::Type::Array, dbus::Signature("v"));
    while (!message.end()) {
        candidates.push_back(readText(message));
    }
    message >> ContainerEnd();
    message.skip(); // 番号
    message >> ContainerEnd() >> ContainerEnd();
    return {std::move(candidates), static_cast<int>(pageSize),
            cursorVisible ? static_cast<int>(cursor) : -1};
}

class Candidate : public CandidateWord {
public:
    Candidate(const std::string &text, std::function<void()> click)
        : CandidateWord(Text(text)), click_(std::move(click)) {}

    void select(InputContext * /*ic*/) const override { click_(); }

private:
    std::function<void()> click_;
};

// fcitx5 の入力コンテキストと、Minomo のコンテキストの対応。
class Context : public InputContextProperty {
public:
    Context(dbus::Bus &bus, InputContext &ic) : bus_(bus), ic_(ic) {}
    ~Context() override { close(); }

    bool open() {
        if (slot_) {
            return true;
        }
        auto request =
            bus_.createMethodCall(SERVICE, "/", FACTORY, "CreateEngine");
        request << "minomo";
        auto reply = request.call(TIMEOUT_US);
        if (reply.isError()) {
            FCITX_ERROR() << "minomo: " << reply.errorMessage();
            return false;
        }
        dbus::ObjectPath path;
        reply >> path;
        path_ = path.path();
        owner_ = reply.sender();
        slot_ = bus_.addMatch(dbus::MatchRule(owner_, path_, ENGINE),
                              [this](dbus::Message &signal) {
                                  receive(signal);
                                  return true;
                              });
        return true;
    }

    // キーを処理したか、応答を待たずに送ったら true。失敗したキーはアプリに渡す。
    bool press(const Key &key) {
        if (!open()) {
            return false;
        }
        const auto &surrounding = ic_.surroundingText();
        if (ic_.capabilityFlags().test(CapabilityFlag::SurroundingText) &&
            surrounding.isValid()) {
            auto message = call(ENGINE, "SetSurroundingText");
            writeText(message, surrounding.text());
            message << static_cast<uint32_t>(surrounding.cursor())
                    << static_cast<uint32_t>(surrounding.anchor());
            message.send();
        }
        auto request = call(ENGINE, "ProcessKeyEvent");
        request << static_cast<uint32_t>(key.sym()) << uint32_t{0}
                << static_cast<uint32_t>(key.states());
        if (async()) {
            auto reply = request.callAsync(TIMEOUT_US, [this](auto &message) {
                replied(message);
                return true;
            });
            if (!reply) {
                fail("ProcessKeyEvent を送れない");
                return false;
            }
            pending_.push_back({key, std::move(reply)});
            return true;
        }
        auto reply = request.call(TIMEOUT_US);
        if (reply.isError()) {
            fail(reply.errorMessage());
            return false;
        }
        bool handled = false;
        reply >> handled;
        // 応答より先に届いたシグナルは、sd-bus のキューに残っている。
        // アプリに渡すキーより先に確定するため、ここで処理する
        while (sd_bus_process(sdBus(), nullptr) > 0) {
        }
        return handled;
    }

    // 入力メソッドが切り替わる前に、入力を確定する。
    void finish() {
        wait();
        commitPreedit();
        reset();
    }

    // 入力を破棄する。応答待ちのキーによる確定は破棄しない。
    void reset() {
        wait();
        if (slot_) {
            call(ENGINE, "Reset").send();
        }
        show("");
    }

private:
    struct Pending {
        Key key;
        std::unique_ptr<dbus::Slot> reply;
    };

    sd_bus *sdBus() { return static_cast<sd_bus *>(bus_.nativeHandle()); }

    // 変換を待つ間に fcitx5 を止めると、input-method-v2 の done を読めず、
    // 古い serial で送った確定を compositor が破棄する。
    // ほかのフロントエンドで応答を待つのは、fcitx5-gtk の GTK 4 版が forwardKey を無視するため。
    // 未確定文字列も応答待ちのキーも無ければ変換は無いので、応答を待って元のイベントのまま渡す。
    bool async() const {
        return ic_.frontendName() == "wayland_v2" &&
               (!pending_.empty() || !ic_.inputPanel().clientPreedit().empty());
    }

    void replied(dbus::Message &reply) {
        if (reply.isError()) {
            fail(reply.errorMessage());
            return;
        }
        bool handled = false;
        reply >> handled;
        const auto done = std::move(pending_.front());
        pending_.pop_front();
        if (!handled) {
            ic_.forwardKey(done.key);
        }
    }

    // 応答待ちのキーが無くなるまで待つ。その間は fcitx5 全体が止まる。
    void wait() {
        while (!pending_.empty()) {
            int result = sd_bus_process(sdBus(), nullptr);
            if (result == 0) {
                result = sd_bus_wait(sdBus(), UINT64_MAX);
            }
            if (result < 0 && result != -EINTR) {
                fail(std::strerror(-result));
            }
        }
    }

    // 表示中の未確定文字列を確定し、応答待ちのキーをすべてアプリに渡す。
    // 次のキーで、起動し直した Minomo に接続する。
    void fail(const std::string &reason) {
        FCITX_ERROR() << "minomo: " << reason;
        // 時間切れのときは、Minomo が動き続けている
        close();
        const auto pending = std::exchange(pending_, {});
        commitPreedit();
        showAuxiliary("");
        hideCandidates();
        for (const auto &[key, reply] : pending) {
            ic_.forwardKey(key);
        }
    }

    void close() {
        if (slot_) {
            call(SERVICE_INTERFACE, "Destroy").send();
            slot_.reset();
        }
    }

    void commitPreedit() {
        const auto text = ic_.inputPanel().clientPreedit().toString();
        // 空文字列を確定すると、GTK 3 は選択中の文字列を削除する
        if (!text.empty()) {
            ic_.commitString(text);
        }
        show("");
    }

    dbus::Message call(const char *interface, const char *method) {
        return bus_.createMethodCall(owner_.c_str(), path_.c_str(), interface,
                                     method);
    }

    void receive(dbus::Message &signal) {
        const auto member = signal.member();
        if (member == "CommitText") {
            ic_.commitString(readText(signal));
        } else if (member == "UpdatePreeditText") {
            show(readText(signal));
        } else if (member == "UpdateAuxiliaryText") {
            showAuxiliary(readText(signal));
        } else if (member == "UpdateLookupTable") {
            const auto table = readLookupTable(signal);
            bool visible = false;
            signal >> visible;
            if (visible) {
                showCandidates(table);
            } else {
                hideCandidates();
            }
        }
    }

    void showCandidates(const LookupTable &table) {
        auto list = std::make_unique<CommonCandidateList>();
        const auto size = table.candidates.size();
        // 数字キーでは候補を選べないので、番号を表示しない
        list->setLabels(std::vector<std::string>(table.pageSize));
        list->setPageSize(table.pageSize);
        list->setLayoutHint(CandidateLayoutHint::Vertical);
        for (uint32_t i = 0; i < size; i++) {
            list->append<Candidate>(table.candidates[i],
                                    [this, i] { click(i); });
        }
        list->setGlobalCursorIndex(table.cursor);
        if (table.cursor >= 0) {
            list->setPage(table.cursor / table.pageSize);
        }
        ic_.inputPanel().setCandidateList(std::move(list));
        ic_.updateUserInterface(UserInterfaceComponent::InputPanel);
    }

    void hideCandidates() {
        ic_.inputPanel().setCandidateList(nullptr);
        ic_.updateUserInterface(UserInterfaceComponent::InputPanel);
    }

    void click(uint32_t index) {
        if (slot_) {
            auto message = call(ENGINE, "CandidateClicked");
            message << index << uint32_t{1} << uint32_t{0};
            message.send();
        }
    }

    void showAuxiliary(const std::string &text) {
        ic_.inputPanel().setAuxUp(Text(text));
        ic_.updateUserInterface(UserInterfaceComponent::InputPanel);
    }

    void show(const std::string &text) {
        Text preedit(text, TextFormatFlag::Underline);
        preedit.setCursor(static_cast<int>(text.size()));
        auto &panel = ic_.inputPanel();
        // フォーカスが外れると、fcitx5 が clientPreedit を確定する
        panel.setClientPreedit(preedit);
        if (!ic_.capabilityFlags().test(CapabilityFlag::Preedit)) {
            panel.setPreedit(preedit);
        }
        ic_.updatePreedit();
        ic_.updateUserInterface(UserInterfaceComponent::InputPanel);
    }

    dbus::Bus &bus_;
    InputContext &ic_;
    // Minomo が再起動すると path が使い回されるので、宛先はサービス名でなく接続の名前にする
    std::string owner_;
    std::string path_;
    // CreateEngine に成功してから、呼び出しに失敗するまでの間だけ値を持つ
    std::unique_ptr<dbus::Slot> slot_;
    // 応答待ちのキー。Minomo は届いた順に応答する
    std::deque<Pending> pending_;
};

class Minomo : public InputMethodEngineV2 {
public:
    explicit Minomo(Instance *instance)
        : bus_(dbus::BusType::Session), contexts_([this](InputContext &ic) {
              return new Context(bus_, ic);
          }) {
        bus_.attachEventLoop(&instance->eventLoop());
        instance->inputContextManager().registerProperty("minomo", &contexts_);
    }

    void activate(const InputMethodEntry & /*entry*/,
                  InputContextEvent &event) override {
        context(event).open();
    }

    void deactivate(const InputMethodEntry &entry,
                    InputContextEvent &event) override {
        if (event.type() == EventType::InputContextSwitchInputMethod) {
            context(event).finish();
        } else {
            reset(entry, event);
        }
    }

    void keyEvent(const InputMethodEntry & /*entry*/, KeyEvent &event) override {
        // 修飾キー単独は Minomo が処理しない。応答を待って渡すと、離したあとに押したことになる
        if (!event.isRelease() && !event.rawKey().isModifier() &&
            context(event).press(event.rawKey())) {
            event.filterAndAccept();
        }
    }

    void reset(const InputMethodEntry & /*entry*/,
               InputContextEvent &event) override {
        context(event).reset();
    }

private:
    Context &context(InputContextEvent &event) {
        return *event.inputContext()->propertyFor(&contexts_);
    }

    // キーの処理中に sd_bus_process を呼ぶので、fcitx5 のほかの処理と接続を共有しない
    dbus::Bus bus_;
    FactoryFor<Context> contexts_;
};

class Factory : public AddonFactory {
    AddonInstance *create(AddonManager *manager) override {
        return new Minomo(manager->instance());
    }
};

} // namespace

FCITX_ADDON_FACTORY_V2(minomo, Factory)
