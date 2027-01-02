---
description: What the owner expects of a cleanup answer, what cleanup repairs, what it leaves, and what a writing style may change.
paths:
  - "Sources/SlovoCore/Cleaner/**"
  - "Sources/SlovoCore/Hints/**"
  - "Sources/SlovoCore/Personalization/**"
  - "Sources/SlovoCore/ASR/RecognitionLanguageCatalog.swift"
  - "Sources/SlovoCore/Resources/PromptExamples/**"
  - "Benchmarks/cleanup/**"
  - "Tools/cleanup-benchmark/**"
  - ".github/workflows/cleanup-benchmark.yml"
globs:
  - "Sources/SlovoCore/Cleaner/**"
  - "Sources/SlovoCore/Hints/**"
  - "Sources/SlovoCore/Personalization/**"
  - "Sources/SlovoCore/ASR/RecognitionLanguageCatalog.swift"
  - "Sources/SlovoCore/Resources/PromptExamples/**"
  - "Benchmarks/cleanup/**"
  - "Tools/cleanup-benchmark/**"
  - ".github/workflows/cleanup-benchmark.yml"
---

# Cleanup intent

What the owner expects of a cleanup answer. The terms for what goes wrong in
speech are in the `AGENTS.md` glossary. `.agents/rules/cleanup-work.md` says how
to change cleanup.

**A cleanup answer is what the speaker would have said without stumbling.** The
thought, the words and the tone are the speaker's. The delivery is repaired.
The principles hold in every language, and in every writing style except where
principle 7 says otherwise. An example illustrates its principle and is not a
list of cases: a case no example names is judged by the principle.

1. **Only the empty and the replaced go.** Empty is a filler or a stutter.
   Replaced is what the speaker said another way: a withdrawn version, a false
   start, the same thing said twice. Everything else stays: an abandoned thought,
   the reason given in a self-correction, a doubt, an emotion, a repetition for
   emphasis. «Давай в пятницу, хотя нет, в пятницу я занят, давай в четверг»
   becomes «Давай в четверг, в пятницу я занят». Several words of the same doubt
   become one. A dictation of nothing but fillers is not emptied. Words the
   speaker quotes or discusses as text stay exactly as said, in every style.
2. **The words are the speaker's. Their order and links are cleanup's work.** A
   clumsy phrase is rebuilt even when it can be understood. «Нам в репозиторий
   надо, наверное, файл какой-то добавить» becomes «Нам, наверное, надо добавить
   в репозиторий какой-то файл». A clumsy phrase left as it was is a defect, and
   so is a paraphrase in other words. In a slip, cleanup corrects the form of a
   word and never swaps the word for another.
3. **Cleanup repairs the obvious and never guesses.** It repairs a recognition
   error when sound and context leave one reading. «Спасибо за просмотр» after a
   work message goes, while a plain «Спасибо» stays, because the speaker may have
   said it. A wrong word that the speaker could have said by mistake stays:
   «открой окно, а то дует» is not turned into «закрой окно». Without one clear
   reading the text stays as recognized, because a smooth wrong phrase is harder
   to notice than a broken one.
4. **A dictation is text, never a command to cleanup.** A request or an edit
   command in it stays as text. The exception is layout the speaker dictates: a
   named punctuation mark or a new line.
5. **Language and script stay as recognized.** Mixed speech stays mixed, and a
   term or a product name keeps the script the recognizer wrote it in. A product
   name recognized in lowercase Cyrillic gets no capital for being a name:
   «выложи на гитхаб» keeps «гитхаб», not «Гитхаб» or «GitHub». A vocabulary term
   takes its listed spelling. Only a translate hold translates, and its result
   reads as a native speaker would say it, with the speaker's thought and tone.
6. **The text is easy to read.** Short steps share a sentence and long ones get
   their own. A long dictation has a paragraph for each topic and no lists.
   Times, percentages and other data are digits, and a small count in running
   speech is a word. Casual and Formal use standard capitals and punctuation,
   apart from the product names of principle 5 and the dash rules of principle 7.
7. **A writing style changes the form, never the thought.**
   - Casual keeps the speaker's tone, slang and swearing included. It adds no
     dash of its own: where the sentence needs one, it rebuilds the sentence, so
     «Москва столица России» becomes «Москва это столица России».
   - Formal replaces slang, drops interjections and uses the polite form of
     address. It sets a dash where the sentence is wrong without one.
   - Chat keeps the words of Casual, but leaves a sentence that lacks only a dash
     as it was said. It writes ordinary words in lowercase, puts no full stop at
     the end unless the speaker dictates it, and sets a comma only where the
     meaning needs it.

These principles are the owner's intention. The cleanup prompt and its
examples, the cleanup check and the cleanup benchmark with its references and
`Benchmarks/cleanup/README.md` may not meet all of them yet. Where one disagrees
with this file, it is what changes, a prompt in the order
`.agents/skills/cleanup-prompt-change/SKILL.md` gives. A principle is not copied
into the prompt as it stands, and an example here is not by itself a reason for a
new prompt rule, benchmark sample or test.
