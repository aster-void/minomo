#include <fcitx-utils/dbus/bus.h>
#include <fcitx-utils/dbus/matchrule.h>
#include <fcitx-utils/log.h>
#include <fcitx/addonfactory.h>
#include <fcitx/addonmanager.h>
#include <fcitx/inputcontext.h>
#include <fcitx/inputcontextmanager.h>
#include <fcitx/inputcontextproperty.h>
#include <fcitx/inputmethodengine.h>
#include <fcitx/inputpanel.h>
#include <fcitx/instance.h>
#include <systemd/sd-bus.h>

namespace {

using namespace fcitx;
using dbus::Container;
using dbus::ContainerEnd;

// PROTOCOL.md
constexpr char SERVICE[] = "io.github.aster_void.Mushin1";
constexpr char FACTORY[] = "io.github.aster_void.Mushin1.Factory";
constexpr char ENGINE[] = "io.github.aster_void.Mushin1.Engine";
constexpr char SERVICE_INTERFACE[] = "io.github.aster_void.Mushin1.Service";
constexpr char TEXT[] = "(sa{sv}sv)";

// 応答を待つ間は fcitx5 全体が止まる。CreateEngine では mushin の起動も待つ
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

// fcitx5 の入力コンテキストと、mushin のコンテキストの対応。
class Context : public InputContextProperty {
public:
    Context(dbus::Bus &bus, InputContext &ic) : bus_(bus), ic_(ic) {}
    ~Context() override {
        if (slot_) {
            call(SERVICE_INTERFACE, "Destroy").send();
        }
    }

    bool open() {
        if (slot_) {
            return true;
        }
        auto request =
            bus_.createMethodCall(SERVICE, "/", FACTORY, "CreateEngine");
        request << "mushin";
        auto reply = request.call(TIMEOUT_US);
        if (reply.isError()) {
            FCITX_ERROR() << "mushin: " << reply.errorMessage();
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

    // キーを処理したら true。失敗したキーはアプリに渡す。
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
        auto reply = request.call(TIMEOUT_US);
        if (reply.isError()) {
            FCITX_ERROR() << "mushin: " << reply.errorMessage();
            // 次のキーで、起動し直した mushin に接続する
            slot_.reset();
            commitPreedit();
            return false;
        }
        bool handled = false;
        reply >> handled;
        // 応答より先に届いたシグナルは、sd-bus のキューに残っている。
        // アプリに渡すキーより先に確定するため、ここで処理する
        while (sd_bus_process(static_cast<sd_bus *>(bus_.nativeHandle()),
                              nullptr) > 0) {
        }
        return handled;
    }

    void commitPreedit() {
        ic_.commitString(ic_.inputPanel().clientPreedit().toString());
        show("");
    }

    void reset() {
        if (slot_) {
            call(ENGINE, "Reset").send();
        }
        show("");
    }

private:
    dbus::Message call(const char *interface, const char *method) {
        return bus_.createMethodCall(owner_.c_str(), path_.c_str(), interface,
                                     method);
    }

    void receive(dbus::Message &signal) {
        const auto member = signal.member();
        auto text = readText(signal);
        if (member == "CommitText") {
            ic_.commitString(text);
        } else if (member == "UpdatePreeditText") {
            show(text);
        } else if (member == "UpdateAuxiliaryText") {
            ic_.inputPanel().setAuxUp(Text(text));
            ic_.updateUserInterface(UserInterfaceComponent::InputPanel);
        }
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
    // mushin が再起動すると path が使い回されるので、宛先はサービス名でなく接続の名前にする
    std::string owner_;
    std::string path_;
    // CreateEngine に成功してから、呼び出しに失敗するまでの間だけ値を持つ
    std::unique_ptr<dbus::Slot> slot_;
};

class Mushin : public InputMethodEngineV2 {
public:
    explicit Mushin(Instance *instance)
        : bus_(dbus::BusType::Session), contexts_([this](InputContext &ic) {
              return new Context(bus_, ic);
          }) {
        bus_.attachEventLoop(&instance->eventLoop());
        instance->inputContextManager().registerProperty("mushin", &contexts_);
    }

    void activate(const InputMethodEntry & /*entry*/,
                  InputContextEvent &event) override {
        context(event).open();
    }

    void deactivate(const InputMethodEntry &entry,
                    InputContextEvent &event) override {
        if (event.type() == EventType::InputContextSwitchInputMethod) {
            context(event).commitPreedit();
        }
        reset(entry, event);
    }

    void keyEvent(const InputMethodEntry & /*entry*/, KeyEvent &event) override {
        if (!event.isRelease() && context(event).press(event.rawKey())) {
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
        return new Mushin(manager->instance());
    }
};

} // namespace

FCITX_ADDON_FACTORY_V2(mushin, Factory)
