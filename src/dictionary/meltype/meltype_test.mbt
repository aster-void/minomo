///|
let parts : Map[String, @dictionary.PartOfSpeech] = {
  "名詞,一般,*,*,*,*,*": PartOfSpeech(1),
  "名詞,固有名詞,一般,*,*,*,*": PartOfSpeech(2),
}

///|
fn parse(files : Array[String]) -> (Array[String], Array[String]) raise {
  let { words, english, } = @meltype.parse(files, parts)
  (
    words.map(w => {
      "\{w.reading} \{w.token.surface} \{w.token.left.0} \{w.token.cost}"
    }),
    english,
  )
}

///|
test "語の辞書を読む" {
  let (words, english) = parse([
    (
      #|# 注釈
      #|#
      #|
      #|裏垢	CLASS NOUN	READING うらあか
      #|神土駅	CLASS PROPER_NOUN	READING ごうどえき RARE
      #|金木研	CLASS PROPER_NOUN	READING かねきけん	READING かねき SHORTENED
      #|価格	CLASS NOUN	READING かがく MISSPELLED
      #|β	CLASS SYMBOL	READING べーた
      #|#⃣	CLASS SYMBOL	READING しゃーぷ
      #|嶋	CLASS NOUN	VARIANT	READING しま
      #|推す	CLASS VERB_GODAN_S	READING おす
      #|GitLab	CLASS PROPER_NOUN	SPELLING gitlab	READING ぎっとらぶ
      #|DeNA	CLASS PROPER_NOUN	SPELLING dena RARE
      #|Suica	CLASS PROPER_NOUN	SPELLING suika
      #|Kobo	CLASS PROPER_NOUN	SPELLING kobo
      #|Gitlab	CLASS NOUN	SPELLING gitlab
      #|K	CLASS NOUN	SPELLING k
      #|TMZ	CLASS NOUN	SPELLING tmz	READING てもぞろみど RARE
      #|Arch Linux	CLASS PROPER_NOUN	SPELLING arch
      #|The Who	CLASS PROPER_NOUN	SPELLING the who RARE
    ),
    "裏垢\tCLASS NOUN\tREADING うらあか RARE\n",
  ])
  assert_eq(words, [
    "うらあか 裏垢 1 5000", "ごうどえき 神土駅 2 7000", "かねきけん 金木研 2 5000",
    "べーた β 1 11000", "しゃーぷ #⃣ 1 11000", "ぎっとらぶ GitLab 2 7000",
    "てもぞろみど TMZ 1 7000",
  ])
  assert_eq(english, ["GitLab"])
}

///|
test "知らない品詞・印を拒否する" {
  for
    line in [
      "語\tCLASS PARTICLE\tREADING ご", "語\tCLASS NOUN\tREADING ご OLD", "語\tREADING ご",
      "語\tCLASS NOUN\tNOTE ご",
    ] {
    let rejected = try parse([line]) catch {
      _ => true
    } noraise {
      _ => false
    }
    assert_true(rejected)
  }
}
