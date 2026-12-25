import Foundation

var failures = 0
func expect(_ actual: String, _ expected: String, _ label: String, line: Int = #line) {
    if actual != expected {
        failures += 1
        print("FAIL \(label) (line \(line))\n  expected: \(expected.debugDescription)\n  actual:   \(actual.debugDescription)")
    }
}
func expect(_ condition: Bool, _ label: String, line: Int = #line) {
    if !condition { failures += 1; print("FAIL \(label) (line \(line))") }
}

// TextCleanup
expect(TextCleanup.clean("Um, so I pushed the fix and, uh, asked for a review."), "So I pushed the fix and asked for a review.", "fillers")
expect(TextCleanup.clean("I I think the the fix works."), "I think the fix works.", "stutters")
expect(TextCleanup.clean("He had had enough."), "He had had enough.", "long repeats kept")
expect(TextCleanup.clean("[BLANK_AUDIO] hello there (laughs)"), "Hello there", "non-speech tags")
expect(TextCleanup.clean("first point. new paragraph. second point"), "First point.\n\nSecond point", "new paragraph")
expect(TextCleanup.clean("one, new line, two"), "One,\nTwo", "new line")
expect(TextCleanup.clean("ship it by Friday, new paragraph, next steps"), "Ship it by Friday\n\nNext steps", "comma before new paragraph goes with the break")
expect(TextCleanup.clean("done. new paragraph next"), "Done.\n\nNext", "sentence punctuation before new paragraph stays")
expect(TextCleanup.clean("hello .  world ,again"), "Hello. World, again", "punctuation spacing")
expect(TextCleanup.clean("the umbrella is here"), "The umbrella is here", "filler not inside words")
expect(TextCleanup.clean("Umm, uhh... yes"), "Yes", "leading fillers with ellipsis")
expect(TextCleanup.clean("hmm"), "", "only filler")
expect(TextCleanup.clean("ok. um. fine"), "Ok. Fine", "filler as sentence")
expect(TextCleanup.clean("Um, so I pushed", options: .init(removeFillers: false)), "Um, so I pushed", "fillers kept when off")

// CleanupProfile
expect(CleanupProfile.for(bundleID: "com.apple.Terminal", focusedRole: nil, focusedDescription: nil) == .code, "profile: Terminal")
expect(CleanupProfile.for(bundleID: "com.jetbrains.intellij", focusedRole: "AXTextArea", focusedDescription: nil) == .code, "profile: JetBrains prefix")
expect(CleanupProfile.for(bundleID: "com.apple.Safari", focusedRole: "AXTextField", focusedDescription: "Address and Search") == .code, "profile: Safari address bar")
expect(CleanupProfile.for(bundleID: "com.google.Chrome", focusedRole: "AXTextField", focusedDescription: "Address and search bar") == .code, "profile: Chrome omnibox")
expect(CleanupProfile.for(bundleID: "com.apple.Safari", focusedRole: "AXTextArea", focusedDescription: nil) == .standard, "profile: Safari textarea")
expect(CleanupProfile.for(bundleID: "com.apple.Safari", focusedRole: "AXTextField", focusedDescription: "Email") == .standard, "profile: Safari plain field")
expect(CleanupProfile.for(bundleID: "com.apple.MobileSMS", focusedRole: nil, focusedDescription: nil) == .casual, "profile: Messages")
expect(CleanupProfile.for(bundleID: "com.apple.TextEdit", focusedRole: "AXTextArea", focusedDescription: nil) == .standard, "profile: TextEdit")
expect(CleanupProfile.for(bundleID: nil, focusedRole: nil, focusedDescription: nil) == .standard, "profile: unknown")

let codeVocab = Vocabulary(text: "GitHub\nDevin\nLocal Flow")
expect(TextCleanup.clean("echo hello from local flow", profile: .code), "echo hello from local flow", "code: lowercase, no period")
expect(TextCleanup.clean("Echo Hello from Local Flow.", profile: .code), "echo hello from local flow", "code: every word lowercased, period dropped")
expect(TextCleanup.clean("Echo Hello from Local Flow.", profile: .code, vocabulary: codeVocab), "echo hello from Local Flow", "code: dictionary term keeps its spelling")
expect(TextCleanup.clean("echo hello from local flow", profile: .code, vocabulary: codeVocab), "echo hello from Local Flow", "code: dictionary spelling applied to lowercase input")
expect(TextCleanup.clean("Export PATH and parse the JSON from the API.", profile: .code), "export PATH and parse the JSON from the API", "code: all-caps tokens stay")
expect(TextCleanup.clean("Run It On A Mac", profile: .code), "run it on a mac", "code: single capitals are not acronyms")
expect(TextCleanup.clean("GitHub status, um, please", profile: .code, vocabulary: codeVocab), "GitHub status please", "code: dictionary capital kept, filler removed")
expect(TextCleanup.clean("git push [BLANK_AUDIO]  origin   main", profile: .code), "git push origin main", "code: tags and whitespace")
expect(TextCleanup.clean("key:value a.b", profile: .code), "key:value a.b", "code: punctuation untouched")
expect(TextCleanup.clean("example dot com", profile: .code), "example.com", "code: spoken domain")
expect(TextCleanup.clean("Example dot com.", profile: .code), "example.com", "code: spoken domain as Whisper gives it")
expect(TextCleanup.clean("a dot product", profile: .code), "a dot product", "code: dot before a plain word stays")
expect(TextCleanup.clean("is it done?", profile: .code), "is it done?", "code: question mark stays")
expect(TextCleanup.clean("hey are you coming", profile: .casual), "Hey are you coming", "casual: capitalised, no period")
expect(TextCleanup.clean("hey are you coming.", profile: .casual), "Hey are you coming", "casual: model's period dropped")
expect(TextCleanup.clean("are you coming?", profile: .casual), "Are you coming?", "casual: question mark kept")
expect(TextCleanup.clean("wait...", profile: .casual), "Wait...", "casual: ellipsis kept")
expect(TextCleanup.clean("hey are you coming.", profile: .standard), "Hey are you coming.", "standard: unchanged")
expect(TextCleanup.clean("hey are you coming."), "Hey are you coming.", "standard is the default")

expect(TextCleanup.isHallucination("Thanks for watching!"), "hallucination: thanks for watching")
expect(TextCleanup.isHallucination(" you "), "hallucination: lone you")
expect(TextCleanup.isHallucination(" Let's get started."), "hallucination: lone let's get started")
expect(!TextCleanup.isHallucination("Okay, let's get started on the report."), "let's get started inside a sentence kept")
expect(TextCleanup.isHallucination(""), "hallucination: empty")
expect(!TextCleanup.isHallucination("Thank you for the help today."), "real sentence kept")
expect(!TextCleanup.isHallucination("Thank you."), "short real reply kept")
expect(TextCleanup.dropTrailingSilenceEcho([" The house has a yellow door.", " You"]) == [" The house has a yellow door."], "trailing lone You dropped")
expect(TextCleanup.dropTrailingSilenceEcho([" Door.", " you.", " "]) == [" Door."], "trailing you + blank dropped")
expect(TextCleanup.dropTrailingSilenceEcho([" I will send it to you"]) == [" I will send it to you"], "you inside a sentence kept")
expect(TextCleanup.dropTrailingSilenceEcho([" Please send it today.", " Thank you."]) == [" Please send it today.", " Thank you."], "trailing Thank you kept")
expect(TextCleanup.fit("And more words.", before: "re", after: ""), " And more words.", "fit: space after word")
expect(TextCleanup.fit("Middle.", before: "rt", after: " end"), " Middle.", "fit: space before, none before existing space")
expect(TextCleanup.fit("Middle", before: "rt", after: "end"), " Middle ", "fit: space both sides")
expect(TextCleanup.fit("Hello", before: "", after: ""), "Hello", "fit: empty field untouched")
expect(TextCleanup.fit("Hello", before: "e ", after: ""), "Hello", "fit: after a space untouched")
expect(TextCleanup.fit("Hello", before: "e\n", after: ""), "Hello", "fit: after newline untouched")
expect(TextCleanup.fit("quoted", before: "(\"", after: "\")"), "quoted", "fit: inside quotes/brackets untouched")

// Vocabulary
let vocab = Vocabulary(text: """
# comment
GitHub
ChatGPT
Next.js
iPhone
Devin
OKR
jay zed => JZ
Local Flow
""")
expect(vocab.terms.count == 8, "terms parsed (\(vocab.terms.count))")
expect(vocab.rules.count == 1, "rules parsed")
expect(vocab.applySpelling(to: "I pushed to git hub and github and GITHUB."), "I pushed to GitHub and GitHub and GitHub.", "github variants")
expect(vocab.applySpelling(to: "ask chat gpt or chat g p t or chatgpt"), "ask ChatGPT or ChatGPT or ChatGPT", "chatgpt variants")
expect(vocab.applySpelling(to: "use nextjs or next js or next.js"), "use Next.js or Next.js or Next.js", "next.js variants")
expect(vocab.applySpelling(to: "my i phone and iphone"), "my iPhone and iPhone", "iphone")
expect(vocab.applySpelling(to: "devin opened it"), "Devin opened it", "capitalized name")
expect(vocab.applySpelling(to: "the o k r and okr"), "the OKR and OKR", "acronym letters")
expect(vocab.applySpelling(to: "ask jay zed"), "ask JZ", "explicit rule")
expect(vocab.applySpelling(to: "local flow and local-flow"), "Local Flow and Local Flow", "multi-word")
expect(vocab.applySpelling(to: "devinsdinner"), "devinsdinner", "no partial word match")
expect(vocab.applySpelling(to: "Ask Devon. Devon's PR is up"), "Ask Devin. Devin's PR is up", "sound-alike: Devon → Devin")
expect(Vocabulary(text: "Devin\nDevon").applySpelling(to: "Devon and Devin"), "Devon and Devin", "sound-alike kept when it's in the dictionary too")
expect(Vocabulary(text: "GitHub").applySpelling(to: "Devon"), "Devon", "sound-alike only when the term is in the dictionary")
expect(vocab.promptHint(limit: 3), "Okay, so here are some names and terms I use a lot: Local Flow, JZ and GitHub.", "prompt hint: own words before base list")
let engHint = Vocabulary(text: VocabularyPack.apply(selected: ["engineering"], previouslySelected: [], to: Vocabulary.defaultText)).promptHint()
expect(engHint.contains("Grok") && engHint.contains("WTC") && engHint.contains("Terraform"), "prompt hint keeps pack terms under the cap")
expect(!vocab.promptHint().lowercased().contains("let's get started"), "prompt hint has no closer to echo")
expect(Vocabulary.isPromptEcho(" Okay, so here are some names and terms I use a lot."), "prompt echo: opener")
expect(Vocabulary.isPromptEcho(vocab.promptHint(limit: 3)), "prompt echo: whole hint")
expect(!Vocabulary.isPromptEcho(" Here are some names for the team: GitHub and ChatGPT."), "prompt echo: real speech kept")
expect(!Vocabulary.isPromptEcho(" Let's get started."), "prompt echo: closer said on its own is kept")
expect(!Vocabulary.isPromptEcho(" Okay, let's get started on the report."), "prompt echo: closer inside real speech kept")
expect(!SpeechGate.hasSpeech([Float](repeating: 0, count: 16_000)), "speech gate: silence")
expect(!SpeechGate.hasSpeech((0..<16_000).map { Float(sin(Double($0))) * 0.001 }), "speech gate: room noise (-63 dB)")
expect(SpeechGate.hasSpeech([Float](repeating: 0, count: 8_000) + (0..<3_200).map { Float(sin(Double($0) * 0.2)) * 0.05 }), "speech gate: short word (-29 dB)")
expect(!SpeechGate.hasSpeech([]), "speech gate: empty")
expect(SpeechGate.isSilentTap([Float](repeating: 0, count: 12_000)), "silent tap: 0.75 s of silence dropped")
expect(!SpeechGate.isSilentTap([Float](repeating: 0, count: 24_000)), "silent tap: 1.5 s of silence still goes to the model")
expect(!SpeechGate.isSilentTap([Float](repeating: 0, count: 4_000) + (0..<4_000).map { Float(sin(Double($0) * 0.2)) * 0.05 }), "silent tap: short word kept")
expect(Vocabulary(text: vocab.text) == vocab, "round trip")
expect(!Vocabulary(text: Vocabulary.defaultText).terms.isEmpty, "default list parses")

// Vocabulary packs
let base = Vocabulary.defaultText + "\nMyOwnWord"
let withEng = VocabularyPack.apply(selected: ["engineering"], previouslySelected: [], to: base)
expect(Vocabulary(text: withEng).terms.contains("Terraform"), "pack adds its terms")
expect(Vocabulary(text: withEng).terms.filter { $0.lowercased() == "github" }.count == 1, "pack does not duplicate base terms")
let withBoth = VocabularyPack.apply(selected: ["engineering", "founder"], previouslySelected: ["engineering"], to: withEng)
expect(Vocabulary(text: withBoth).terms.contains("cap table"), "second pack adds")
let backToFounder = VocabularyPack.apply(selected: ["founder"], previouslySelected: ["engineering", "founder"], to: withBoth)
let t = Vocabulary(text: backToFounder).terms
expect(!t.contains("Terraform"), "deselected pack's terms removed")
expect(t.contains("cap table") && t.contains("MyOwnWord") && t.contains("GitHub"), "other pack, user and base terms kept")
expect(t.contains("QuickBooks"), "term shared with a still-selected pack kept")
let none = VocabularyPack.apply(selected: [], previouslySelected: ["founder"], to: backToFounder)
expect(Vocabulary(text: none) == Vocabulary(text: base), "removing all packs restores the original list")
let oldEng = base + "\nTerraform\nMyOwnWord"
let upgraded = VocabularyPack.addNewTerms(selected: ["engineering"], offered: ["terraform", "docker"], to: oldEng)
let upTerms = Vocabulary(text: upgraded.text).terms
expect(upTerms.contains("Grok") && upTerms.contains("WTC") && upTerms.contains("MyOwnWord"), "update adds new pack words, keeps own words")
expect(!upTerms.contains("Docker"), "update doesn't bring back a pack word the user deleted")
expect(upTerms.filter { $0.lowercased() == "terraform" }.count == 1, "update doesn't duplicate words already there")
expect(upgraded.offered.contains("grok") && upgraded.offered.contains("react"), "update remembers what it added")
let again = VocabularyPack.addNewTerms(selected: ["engineering"], offered: upgraded.offered, to: upgraded.text.replacingOccurrences(of: "\nGrok", with: ""))
expect(!Vocabulary(text: again.text).terms.contains("Grok"), "a word deleted after the update stays deleted")
expect(VocabularyPack.addNewTerms(selected: [], offered: [], to: base).text == base, "no packs: list unchanged")
for p in VocabularyPack.all { expect(Set(p.terms.map { $0.lowercased() }).count == p.terms.count, "no duplicates inside pack \(p.id)") }
expect(vocab.keyterms().contains("Local Flow"), "keyterms")

// EnvironmentKeys
let env = EnvironmentKeys.parse("""
# export OPENAI_API_KEY=sk-commented-out-1234
export OPENAI_API_KEY="sk-test-1234567890"
ELEVENLABS_API_KEY='el-abcdefghij' # trailing comment
set -gx GEMINI_API_KEY AIza-fish-key-12345
export OTHER=1
""", source: "~/.zshrc")
expect(env.map(\.name) == ["OPENAI_API_KEY", "ELEVENLABS_API_KEY", "GEMINI_API_KEY"], "env names \(env.map(\.name))")
expect(env.first?.value == "sk-test-1234567890", "env value")
expect(EnvironmentKeys.masked("sk-test-1234567890") == "sk-t…7890", "mask")
let home = URL(fileURLWithPath: "/Users/me")
let sourced = EnvironmentKeys.sourcedFiles(in: """
source ~/.config/shell/private.env
. "$HOME/.secrets"   # comment
source .aliases
source /etc/profile
source $OTHER/x
# source ~/.commented
export FOO=bar
""", home: home)
expect(sourced.map(\.path) == ["/Users/me/.config/shell/private.env", "/Users/me/.secrets", "/Users/me/.aliases"], "sourced files \(sourced.map(\.path))")
expect(EnvironmentKeys.display(URL(fileURLWithPath: "/Users/me/.config/shell/private.env"), home: home) == "~/.config/shell/private.env", "display path")
let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("lf-env-\(UUID().uuidString)")
try! FileManager.default.createDirectory(at: tmp.appendingPathComponent(".config/shell"), withIntermediateDirectories: true)
try! "source ~/.config/shell/private.env\n".write(to: tmp.appendingPathComponent(".zshrc"), atomically: true, encoding: .utf8)
try! "export GEMINI_API_KEY=AIza-from-private-env-1\nsource ~/.deeper\n".write(to: tmp.appendingPathComponent(".config/shell/private.env"), atomically: true, encoding: .utf8)
try! "export OPENAI_API_KEY=sk-too-deep-12345\n".write(to: tmp.appendingPathComponent(".deeper"), atomically: true, encoding: .utf8)
let scanned = EnvironmentKeys.scan(home: tmp, environment: [:])
expect(scanned.map(\.name) == ["GEMINI_API_KEY"], "scan follows one level of source \(scanned.map(\.name))")
expect(scanned.first?.source == "~/.config/shell/private.env", "scan source \(scanned.first?.source ?? "")")
try? FileManager.default.removeItem(at: tmp)

// MixtureOfExperts
let moe = [MixtureOfExperts.Transcript(service: "OpenAI", text: "I pushed to git hub today."),
           MixtureOfExperts.Transcript(service: "ElevenLabs", text: " I pushed to GitHub today. "),
           MixtureOfExperts.Transcript(service: "Google Gemini", text: "I pushed to GitHub today")]
let prompt = MixtureOfExperts.mergePrompt(moe, terms: ["GitHub", "Devin"])
expect(prompt.contains("3 transcripts"), "prompt counts transcripts")
expect(prompt.contains("Transcript 2 (ElevenLabs):\nI pushed to GitHub today."), "prompt lists trimmed transcripts")
expect(prompt.contains("GitHub, Devin."), "prompt carries dictionary terms")
expect(!MixtureOfExperts.mergePrompt(moe, terms: []).contains("Spell these"), "no dictionary line without terms")
expect(MixtureOfExperts.cleanAnswer("```\nHello there.\n```"), "Hello there.", "clean: fences")
expect(MixtureOfExperts.cleanAnswer("```text\nHello there.\n```\n"), "Hello there.", "clean: fence with language")
expect(MixtureOfExperts.cleanAnswer("\"Hello there.\""), "Hello there.", "clean: quotes")
expect(MixtureOfExperts.cleanAnswer("“Hello there.”"), "Hello there.", "clean: curly quotes")
expect(MixtureOfExperts.cleanAnswer("Transcript: Hello there."), "Hello there.", "clean: label")
expect(MixtureOfExperts.cleanAnswer("He said \"hi\" and left."), "He said \"hi\" and left.", "clean: inner quotes kept")
expect(MixtureOfExperts.cleanAnswer("  Plain.  "), "Plain.", "clean: trim")
expect(MixtureOfExperts.engineLabel(services: ["OpenAI", "ElevenLabs", "Google Gemini"], merger: "gpt-5.4-mini"),
       "Mixture of experts (OpenAI + ElevenLabs + Google Gemini → gpt-5.4-mini)", "engine label merged")
expect(MixtureOfExperts.engineLabel(services: ["ElevenLabs"], merger: nil), "Mixture of experts (ElevenLabs only)", "engine label single")
expect(MixtureOfExperts.engineLabel(services: ["ElevenLabs", "Google Gemini"], merger: nil), "Mixture of experts (ElevenLabs + Google Gemini, not merged)", "engine label unmerged")
expect(MixtureOfExperts.bestSingle(Array(moe[1...]), preference: ["OpenAI", "ElevenLabs", "Google Gemini"])?.service == "ElevenLabs", "best single by preference")
expect(MixtureOfExperts.bestSingle([], preference: ["OpenAI"]) == nil, "best single of nothing")
expect(MixtureOfExperts.transcribingLabel(modelCount: 3), "Transcribing with 3 models…", "bar label")
expect(MixtureOfExperts.transcribingLabel(modelCount: 1), "Transcribing…", "bar label single")

// Version
expect(Version("v1.2.3")! > Version("1.2")!, "version compare")
expect(Version("0.10.0")! > Version("0.9.9")!, "version numeric compare")
expect(Version("abc") == nil, "bad version")


// Hotkey
let ctrl = Hotkey.controlFlag, opt = Hotkey.optionFlag, shift = Hotkey.shiftFlag, cmd = Hotkey.commandFlag, fnFlag = Hotkey.functionFlag
expect(Hotkey(keyCode: 49, modifiers: ctrl).displayName, "⌃Space", "displayName ctrl space")
expect(Hotkey(keyCode: 2, modifiers: opt | cmd).displayName, "⌥⌘D", "displayName opt cmd D")
expect(Hotkey(keyCode: 49, modifiers: shift | opt).displayName, "⌥⇧Space", "displayName macOS modifier order")
expect(Hotkey(keyCode: 123, modifiers: ctrl).displayName, "⌃←", "displayName arrow")
expect(Hotkey(keyCode: 96, modifiers: 0).displayName, "F5", "displayName bare F-key")
expect(Hotkey(keyCode: 36, modifiers: cmd | shift).displayName, "⇧⌘↩", "displayName return")
expect(Hotkey.fn.displayName, "Fn", "displayName fn")
expect(Hotkey.rightOption.displayName, "Right ⌥", "displayName right option")
expect(Hotkey.comboModifiers(ctrl | fnFlag | Hotkey.numericPadFlag | Hotkey.capsLockFlag | 0x1234) == ctrl, "comboModifiers strips fn/keypad/capslock/device bits")

var rec = HotkeyRecording()
expect(rec.handle(.flagsChanged(keyCode: 59, flags: ctrl)) == .recording(modifiers: ctrl), "ctrl down shows live, no commit")
expect(rec.handle(.keyDown(keyCode: 49, flags: ctrl)) == .committed(Hotkey(keyCode: 49, modifiers: ctrl)), "ctrl space commits combo")

rec = HotkeyRecording()
_ = rec.handle(.flagsChanged(keyCode: 58, flags: opt))
expect(rec.handle(.flagsChanged(keyCode: 55, flags: opt | cmd)) == .recording(modifiers: opt | cmd), "second modifier adds live")
expect(rec.handle(.keyDown(keyCode: 2, flags: opt | cmd)) == .committed(Hotkey(keyCode: 2, modifiers: opt | cmd)), "opt cmd D commits")

rec = HotkeyRecording()
_ = rec.handle(.flagsChanged(keyCode: 56, flags: shift))
_ = rec.handle(.flagsChanged(keyCode: 58, flags: shift | opt))
expect(rec.handle(.keyDown(keyCode: 49, flags: shift | opt | Hotkey.capsLockFlag)) == .committed(Hotkey(keyCode: 49, modifiers: shift | opt)), "shift opt space commits, caps lock ignored")

rec = HotkeyRecording()
expect(rec.handle(.flagsChanged(keyCode: 61, flags: opt)) == .recording(modifiers: opt), "right option down waits")
expect(rec.handle(.flagsChanged(keyCode: 61, flags: 0)) == .committed(.rightOption), "right option released alone commits modifier-only")

rec = HotkeyRecording()
_ = rec.handle(.flagsChanged(keyCode: 63, flags: fnFlag))
expect(rec.handle(.flagsChanged(keyCode: 63, flags: 0)) == .committed(.fn), "fn alone still records as Fn")

rec = HotkeyRecording()
_ = rec.handle(.flagsChanged(keyCode: 56, flags: shift))
_ = rec.handle(.flagsChanged(keyCode: 58, flags: shift | opt))
expect(rec.handle(.flagsChanged(keyCode: 58, flags: shift)) == .recording(modifiers: shift), "releasing one of two modifiers keeps recording")
expect(rec.handle(.flagsChanged(keyCode: 56, flags: 0)) == .recording(modifiers: 0), "two modifiers released with no key: nothing committed")

rec = HotkeyRecording()
_ = rec.handle(.flagsChanged(keyCode: 59, flags: ctrl))
expect(rec.handle(.keyDown(keyCode: 53, flags: ctrl)) == .cancelled, "esc cancels")

rec = HotkeyRecording()
expect(rec.handle(.keyDown(keyCode: 49, flags: 0)) == .recording(modifiers: 0), "bare space is refused")
expect(rec.handle(.keyDown(keyCode: 96, flags: fnFlag)) == .committed(Hotkey(keyCode: 96, modifiers: 0)), "bare F5 is allowed, fn bit dropped")

rec = HotkeyRecording()
_ = rec.handle(.flagsChanged(keyCode: 59, flags: ctrl))
expect(rec.handle(.keyDown(keyCode: 123, flags: ctrl | fnFlag | Hotkey.numericPadFlag)) == .committed(Hotkey(keyCode: 123, modifiers: ctrl)), "ctrl left arrow drops the fn/keypad bits")

let tapped: UInt = ctrl | 0x2000_0000  // NSEvent(cgEvent:) carries undocumented high bits
expect(Hotkey.comboModifiers(tapped) == ctrl, "tapped events' extra bits are dropped for matching")
rec = HotkeyRecording()
_ = rec.handle(.flagsChanged(keyCode: 59, flags: tapped))
expect(rec.handle(.flagsChanged(keyCode: 59, flags: 0x2000_0000)) == .committed(Hotkey(keyCode: 59, modifiers: ctrl)), "release with extra bits still counts as all-up")

// ModelSource: Hugging Face links
let hfResolve = ModelSource.parseHuggingFace("https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.en.bin")
expect(try! hfResolve.get().downloadURL.absoluteString, "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.en.bin", "hf resolve link kept")
expect(try! hfResolve.get().fileName, "ggml-base.en.bin", "hf file name")
expect(try! hfResolve.get().repo, "ggerganov/whisper.cpp", "hf repo")
let hfBlob = ModelSource.parseHuggingFace("https://huggingface.co/ggerganov/whisper.cpp/blob/main/ggml-tiny.bin")
expect(try! hfBlob.get().downloadURL.absoluteString, "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-tiny.bin", "hf blob rewritten to resolve")
let hfQuery = ModelSource.parseHuggingFace(" huggingface.co/someone/models/resolve/v2/sub/dir/ggml-custom.bin?download=true ")
expect(try! hfQuery.get().downloadURL.absoluteString, "https://huggingface.co/someone/models/resolve/v2/sub/dir/ggml-custom.bin", "hf scheme added, query dropped, subdir kept")
expect(try! hfQuery.get().revision, "v2", "hf revision")
expect(ModelSource.parseHuggingFace("https://hf.co/a/b/blob/main/ggml-x.bin").map(\.downloadURL.host) == .success("huggingface.co"), "hf.co maps to huggingface.co")
expect(ModelSource.parseHuggingFace("https://example.com/a/b/resolve/main/ggml-x.bin") == .failure(.notHuggingFace), "non-HF host refused")
expect(ModelSource.parseHuggingFace("https://huggingface.co/ggerganov/whisper.cpp") == .failure(.notAFile), "repo page refused")
expect(ModelSource.parseHuggingFace("https://huggingface.co/ggerganov/whisper.cpp/tree/main") == .failure(.notAFile), "tree page refused")
expect(ModelSource.parseHuggingFace("https://huggingface.co/ggerganov/whisper.cpp/resolve/main/README.md") == .failure(.notBin), "non-.bin refused")
expect(ModelSource.parseHuggingFace("https://huggingface.co/a/b/resolve/main/model.gguf") == .failure(.notBin), "gguf refused")
expect(ModelSource.parseHuggingFace("") == .failure(.notAURL), "empty refused")
expect(ModelSource.parseHuggingFace("not a url at all") == .failure(.notAURL), "garbage refused")

// ModelSource: ggml magic (0x67676d6c little-endian = bytes "lmgg")
expect(ModelSource.hasGgmlMagic(Data("lmgg....".utf8)), "ggml magic accepted")
expect(ModelSource.hasGgmlMagic(Data([0x6c, 0x6d, 0x67, 0x67])), "ggml magic bytes accepted")
expect(!ModelSource.hasGgmlMagic(Data("ggml....".utf8)), "big-endian spelling refused")
expect(!ModelSource.hasGgmlMagic(Data("GGUF....".utf8)), "gguf refused")
expect(!ModelSource.hasGgmlMagic(Data("<!DOCTYPE html>".utf8)), "html page refused")
expect(!ModelSource.hasGgmlMagic(Data([0x6c, 0x6d])), "short file refused")
let magicFile = FileManager.default.temporaryDirectory.appendingPathComponent("lf-magic-\(UUID().uuidString).bin")
try! Data("lmgg".utf8 + [UInt8](repeating: 0, count: 64)).write(to: magicFile)
expect(ModelSource.isGgmlModel(at: magicFile), "magic read from disk")
try! Data("nope".utf8).write(to: magicFile)
expect(!ModelSource.isGgmlModel(at: magicFile), "bad file on disk refused")
try? FileManager.default.removeItem(at: magicFile)
expect(!ModelSource.isGgmlModel(at: magicFile), "missing file refused")
expect(ModelSource.displayName(forFile: "ggml-base.en.bin"), "base.en", "display name strips ggml-/.bin")
expect(ModelSource.displayName(forFile: "my-model.bin"), "my-model", "display name without prefix")
expect(ModelSource.displayName(forFile: "ggml-large-v3-turbo-q5_0.bin"), "large-v3-turbo-q5_0", "display name quantised")

// TranscriptionDetails: the History "Details" text
var local = TranscriptionDetails(mode: .local, seconds: 1.42, finalFrom: "Whisper Best")
expect(local.text, "Local · Whisper Best · 1.4 s", "details: local is model + seconds only")
var cloud = TranscriptionDetails(mode: .cloud, seconds: 5.2, finalFrom: "Whisper Best (local)")
cloud.attempts = [
    .init(service: "OpenAI", model: "gpt-4o-transcribe", tries: 3, error: "Server error 429", seconds: 4.0, transcript: nil),
    .init(service: "Whisper Best (local)", model: nil, tries: 1, error: nil, seconds: 1.1, transcript: nil),
]
cloud.usedLocalFallback = true
cloud.fallbackReason = "OpenAI failed (Server error 429). Used the local model instead."
expect(cloud.text, """
Cloud · 5.2 s
✗ OpenAI (gpt-4o-transcribe) — failed after 3 tries: Server error 429
✓ Whisper Best (local) — 1 try, 1.1 s
Local fallback used: Whisper Best (local)
Why: OpenAI failed (Server error 429). Used the local model instead.
""".trimmingCharacters(in: .newlines), "details: cloud fallback")
var mix = TranscriptionDetails(mode: .mixture, seconds: 12.0, finalFrom: "ElevenLabs")
mix.attempts = [
    .init(service: "ElevenLabs", model: "scribe_v2", tries: 1, error: nil, seconds: 0.7, transcript: "hello there "),
    .init(service: "Google Gemini", model: "gemini-3.5-flash", tries: 0, error: "The request timed out.", seconds: 25, transcript: nil),
]
mix.mergeError = "no OpenAI key; used ElevenLabs alone"
expect(mix.text, """
Mixture of experts · 2 services, 1 answered · 12 s
✓ ElevenLabs (scribe_v2) — 1 try, 0.7 s
    “hello there”
✗ Google Gemini (gemini-3.5-flash) — The request timed out.
Merge: no OpenAI key; used ElevenLabs alone
Final text from ElevenLabs
""".trimmingCharacters(in: .newlines), "details: mixture unmerged")
mix.merger = "OpenAI gpt-5.4-mini (0.9 s)"
mix.mergeError = nil
expect(mix.text.hasSuffix("Merged by OpenAI gpt-5.4-mini (0.9 s) → final text"), "details: merged line last")
// Old history entries (no details) still decode
struct OldEntry: Codable { let text: String; let details: TranscriptionDetails? }
let decoded = try! JSONDecoder().decode(OldEntry.self, from: Data(#"{"text":"hi"}"#.utf8))
expect(decoded.details == nil && decoded.text == "hi", "details: optional decodes from old JSON")
let roundTrip = try! JSONDecoder().decode(TranscriptionDetails.self, from: try! JSONEncoder().encode(cloud))
expect(roundTrip == cloud, "details: Codable round trip")

// AudioChunker
let rate = AudioChunker.sampleRate
func tone(seconds: Double, quietAt: [Double] = []) -> [Float] {
    var out = [Float](repeating: 0.3, count: Int(seconds * Double(rate)))
    for at in quietAt { for i in Int(at * Double(rate))..<Int((at + 0.5) * Double(rate)) where i < out.count { out[i] = 0.001 } }
    return out
}
expect(AudioChunker.ranges(tone(seconds: 10)) == [0..<(10 * rate)], "chunker: short audio is one part")
expect(AudioChunker.ranges([]).isEmpty, "chunker: empty audio")
let long = tone(seconds: 700, quietAt: [290, 560])
let parts = AudioChunker.ranges(long)
expect(parts.count == 3, "chunker: 700 s → 3 parts (got \(parts.count))")
expect(parts.first?.lowerBound == 0 && parts.last?.upperBound == long.count, "chunker: covers the whole file")
expect(zip(parts, parts.dropFirst()).allSatisfy { $0.upperBound == $1.lowerBound }, "chunker: parts are contiguous")
expect(parts.allSatisfy { Double($0.count) / Double(rate) <= AudioChunker.maxSeconds }, "chunker: every part fits an upload")
let firstCut = Double(parts[0].upperBound) / Double(rate)
expect(firstCut > 289.9 && firstCut < 290.6, "chunker: cut lands in the pause (\(firstCut))")
let secondCut = Double(parts[1].upperBound) / Double(rate)
expect(secondCut > 559.9 && secondCut < 560.6, "chunker: second cut lands in the pause (\(secondCut))")
expect(AudioChunker.ranges(tone(seconds: 300.5, quietAt: [299.9])).count == 1, "chunker: a tail under 1 s joins the last part")
let flat = AudioChunker.ranges(tone(seconds: 300.5))
expect(flat.count == 1 && flat[0].upperBound == Int(300.5 * Double(rate)), "chunker: no pause → one part reaching the end")
expect(AudioChunker.join("Hello there.", " next part") == "Hello there.\n\nnext part", "join: paragraph after a sentence")
expect(AudioChunker.join("and then we", "kept talking") == "and then we kept talking", "join: space mid-sentence")
expect(AudioChunker.join("", "first") == "first", "join: empty head")
var longDetails = TranscriptionDetails(mode: .local, seconds: 90, finalFrom: "Whisper Tiny")
longDetails.parts = 12
expect(longDetails.text.hasPrefix("Transcribed in 12 parts of up to 5 minutes; the lines below are for part 1.\nLocal · Whisper Tiny · 90 s"), "details: parts line")


// AutoGain: a quiet microphone still moves the waveform
var quiet = AutoGain()
var quietLevels: [Float] = []
for i in 0..<400 {
    // room noise at -58 dB, speech bursts at -44 dB (an input volume of ~25%)
    let speaking = (i / 40) % 2 == 1
    quietLevels.append(quiet.level(rms: speaking ? 0.0063 : 0.0013))
}
let quietSpeech = quietLevels.enumerated().filter { ($0.offset / 40) % 2 == 1 }.map(\.element)
let quietNoise = quietLevels.enumerated().filter { ($0.offset / 40) % 2 == 0 }.map(\.element).dropFirst(40)
expect((quietSpeech.max() ?? 0) > 0.7, "autogain: quiet speech fills the bars (\(quietSpeech.max() ?? 0))")
expect((quietNoise.max() ?? 1) < 0.25, "autogain: room noise between words stays low (\(quietNoise.max() ?? 1))")
var loud = AutoGain()
var loudTop: Float = 0
for i in 0..<200 { loudTop = max(loudTop, loud.level(rms: i % 2 == 0 ? 0.2 : 0.002)) }
expect(loudTop > 0.9, "autogain: loud speech still reaches the top (\(loudTop))")
var steady = AutoGain()
var flatLevel: Float = 1
for _ in 0..<300 { flatLevel = steady.level(rms: 0.001) }
expect(flatLevel < 0.1, "autogain: steady noise alone is not a waveform (\(flatLevel))")

// FnKeyAction (System Settings → Keyboard → "Press 🌐 key to")
expect(FnKeyAction(usageType: nil) == .systemDefault, "fn action: unset is the system default")
expect(FnKeyAction(usageType: 0) == .doNothing, "fn action: 0 is Do Nothing")
expect(FnKeyAction(usageType: 1) == .changeInputSource, "fn action: 1 is input source")
expect(FnKeyAction(usageType: 2) == .showEmoji, "fn action: 2 is emoji")
expect(FnKeyAction(usageType: 3) == .startDictation, "fn action: 3 is dictation")
expect(FnKeyAction(usageType: 9) == .doNothing, "fn action: unknown value is Do Nothing")
expect(FnKeyAction.doNothing.note == nil, "fn action: no note only for an explicit Do Nothing")
expect(FnKeyAction(usageType: nil).note != nil, "fn action: unset shows the note")
expect(FnKeyAction.showEmoji.note ?? "", "Pressing Fn also opens Emoji & Symbols.", "fn action: emoji note")

// TapTracker
var taps = TapTracker()
taps.pressed(at: 10.00)
expect(!taps.released(at: 10.08), "taps: one tap is not a double-tap")
taps.pressed(at: 10.20)
expect(taps.released(at: 10.28), "taps: two quick taps")
taps.pressed(at: 10.40)
expect(!taps.released(at: 10.48), "taps: a third tap starts over")
taps.reset()
taps.pressed(at: 20.0)
expect(!taps.released(at: 20.6), "taps: a hold is not a tap")
taps.pressed(at: 20.7)
expect(!taps.released(at: 20.78), "taps: a tap after a hold is the first tap")
taps.pressed(at: 21.5)
expect(!taps.released(at: 21.58), "taps: two taps too far apart")
taps.reset()
taps.pressed(at: 30.0)
_ = taps.released(at: 30.08)
taps.reset()
taps.pressed(at: 30.2)
expect(!taps.released(at: 30.28), "taps: a shortcut in between starts over")
taps.reset()
expect(!taps.released(at: 40.0), "taps: a release with no press is not a tap")
taps.pressed(at: 40.1)
expect(!taps.released(at: 40.18), "taps: a stray release does not count as the first tap")
taps.reset()
taps.pressed(at: 0)
expect(!taps.released(at: TapTracker.maxHold), "taps: a press of exactly the hold limit is a hold")
taps.pressed(at: 0.4)
expect(!taps.released(at: 0.48), "taps: a tap after a limit-length hold is the first tap")
taps.reset()
taps.pressed(at: 60.0)
_ = taps.released(at: 60.29)
taps.pressed(at: 60.35)
expect(taps.released(at: 60.64), "taps: two presses just under the hold limit")
taps.reset()
taps.pressed(at: -0.1)
_ = taps.released(at: 0)
taps.pressed(at: 0.4)
expect(!taps.released(at: TapTracker.doubleTapWindow), "taps: a second tap ending exactly at the window is too late")
taps.pressed(at: 0.7)
expect(taps.released(at: 0.78), "taps: the late tap still counts as a first tap")
taps.reset()
taps.pressed(at: 80.0)
_ = taps.released(at: 80.08)
taps.pressed(at: 80.2)
expect(!taps.released(at: 80.9), "taps: a tap then a hold is not a double-tap")
taps.pressed(at: 81.0)
expect(!taps.released(at: 81.08), "taps: a hold clears the earlier tap")
taps.reset()
taps.pressed(at: 90.0)
_ = taps.released(at: 90.08)
taps.pressed(at: 90.2)
_ = taps.released(at: 90.28)
taps.pressed(at: 90.4)
_ = taps.released(at: 90.48)
taps.pressed(at: 90.6)
expect(taps.released(at: 90.68), "taps: four quick taps are two double-taps")
// Event times are what count: taps 80 ms long and 120 ms apart are a double-tap however late they are handled.
for start in stride(from: 100.0, to: 2100.0, by: 100.0) {
    var fresh = TapTracker()
    fresh.pressed(at: start)
    let first = fresh.released(at: start + 0.08)
    fresh.pressed(at: start + 0.2)
    expect(!first && fresh.released(at: start + 0.28), "taps: double-tap at uptime \(start)")
}
// Every hold from 0.3 s up, alone or after a tap, is never a double-tap.
for hold in stride(from: 0.3, through: 5.0, by: 0.1) {
    var fresh = TapTracker()
    fresh.pressed(at: 1.0)
    _ = fresh.released(at: 1.08)
    fresh.pressed(at: 1.2)
    expect(!fresh.released(at: 1.2 + hold), "taps: tap then a \(hold) s hold")
}


// Esc: what is kept
func tone(_ seconds: Double, amplitude: Float) -> [Float] {
    (0..<Int(seconds * Double(rate))).map { amplitude * Float(sin(Double($0) * 2 * .pi * 220 / Double(rate))) }
}
func silence(_ seconds: Double) -> [Float] { [Float](repeating: 0, count: Int(seconds * Double(rate))) }
func kept(_ samples: [Float], keep: Bool = true, listening: Bool = true, mic: Bool = true) -> Bool {
    EscPolicy.keepsRecording(keepRecording: keep, listening: listening, microphoneAllowed: mic,
                             duration: Double(samples.count) / Double(rate), samples: samples, sampleRate: rate)
}
expect(kept(tone(300, amplitude: 0.1)), "esc: a five minute voice note is kept")
expect(kept(tone(2, amplitude: 0.1)), "esc: two seconds of speech is kept")
expect(kept(tone(0.5, amplitude: 0.1)), "esc: half a second of speech is kept")
expect(kept(tone(0.36, amplitude: 0.1)), "esc: speech just over the tap length is kept")
expect(kept(tone(60, amplitude: 0.004)), "esc: a quiet microphone is kept (-48 dB)")
expect(kept(tone(60, amplitude: 0.0005)), "esc: a long, very quiet recording is kept rather than lost")
expect(kept(silence(1) + tone(1, amplitude: 0.1)), "esc: speech after a pause is kept")
expect(kept(tone(1, amplitude: 0.1) + silence(120)), "esc: speech followed by a long silence is kept")
expect(!kept(tone(0.06, amplitude: 0.1)), "esc: an accidental tap leaves nothing")
expect(!kept(tone(0.35, amplitude: 0.1)), "esc: exactly the tap length leaves nothing")
expect(!kept(silence(0.65)), "esc: a short silent press leaves nothing")
expect(!kept(tone(0.9, amplitude: 0.0005)), "esc: a short press with only room noise leaves nothing")
expect(!kept([]), "esc: no audio leaves nothing")
expect(!kept(tone(300, amplitude: 0.1), keep: false), "esc: a shortcut chord never keeps the recording")
expect(!kept(tone(300, amplitude: 0.1), listening: false), "esc: nothing is kept when not listening")
expect(!kept(tone(300, amplitude: 0.1), mic: false), "esc: nothing is kept when the microphone is turned off")
// Esc keeps exactly what a normal dictation would have transcribed.
for seconds in [0.0, 0.1, 0.35, 0.36, 0.5, 0.99, 1.0, 1.01, 2, 30, 300] {
    for amplitude in [Float(0), 0.0005, 0.004, 0.05, 0.5] {
        let samples = tone(seconds, amplitude: amplitude)
        let duration = Double(samples.count) / Double(rate)
        expect(kept(samples) == EscPolicy.isDictation(samples, duration: duration, sampleRate: rate),
               "esc: same bar as a normal dictation (\(seconds) s at \(amplitude))")
        expect(EscPolicy.isDictation(samples, duration: duration, sampleRate: rate)
               == (duration > 0.35 && !SpeechGate.isSilentTap(samples, sampleRate: rate)),
               "dictation gate unchanged (\(seconds) s at \(amplitude))")
        expect(!kept(samples, keep: false), "esc: chord keeps nothing (\(seconds) s at \(amplitude))")
    }
}

// HistoryEntry: cancelled rows
let cancelID = UUID()
let cancelDate = Date(timeIntervalSince1970: 1_800_000_000)
let cancelledRow = HistoryEntry.cancelled(id: cancelID, date: cancelDate, engine: "Local · Whisper Tiny", duration: 301.5,
                                          audioFileName: "\(cancelID.uuidString).wav")
expect(cancelledRow.cancelled == true, "cancelled row: marked cancelled")
expect(cancelledRow.text, "", "cancelled row: no text")
expect(cancelledRow.rawText, "", "cancelled row: no raw text")
expect(cancelledRow.error ?? "", "Cancelled, not transcribed.", "cancelled row: message")
expect(cancelledRow.failed, "cancelled row: shown with the Transcribe button, like a failed one")
expect(cancelledRow.audioFileName ?? "", "\(cancelID.uuidString).wav", "cancelled row: keeps its recording")
expect(cancelledRow.durationSeconds == 301.5, "cancelled row: duration")
expect(cancelledRow.id == cancelID && cancelledRow.date == cancelDate, "cancelled row: id and date")
if let data = try? JSONEncoder().encode([cancelledRow]), let back = try? JSONDecoder().decode([HistoryEntry].self, from: data) {
    expect(back == [cancelledRow], "cancelled row: survives a save and load")
} else {
    expect(false, "cancelled row: encodes and decodes")
}
// History written before this field existed still loads.
let oldJSON = """
[{"id":"\(UUID().uuidString)","date":700000000,"text":"Hello there","rawText":"hello there","engine":"Local","durationSeconds":2.5,"audioFileName":"a.wav"},
 {"id":"\(UUID().uuidString)","date":700000001,"text":"","rawText":"","engine":"Local","durationSeconds":4,"audioFileName":"b.wav","error":"Didn't catch anything."}]
"""
if let old = try? JSONDecoder().decode([HistoryEntry].self, from: Data(oldJSON.utf8)) {
    expect(old.count == 2 && old.allSatisfy { $0.cancelled == nil }, "history from an older build loads, nothing cancelled")
    expect(old[0].text, "Hello there", "history from an older build keeps its text")
    expect(old[1].failed && old[1].cancelled != true, "an older failed row is still a Retry row")
} else {
    expect(false, "history from an older build decodes")
}
if let data = try? JSONEncoder().encode(cancelledRow), let json = String(data: data, encoding: .utf8) {
    expect(json.contains("\"cancelled\":true"), "cancelled row: the flag is written")
}
var transcribedRow = cancelledRow
transcribedRow.cancelled = nil
transcribedRow.error = nil
transcribedRow.text = "Hello"
expect(!transcribedRow.failed && transcribedRow.cancelled == nil, "cancelled row: becomes a normal row once transcribed")
if let data = try? JSONEncoder().encode(transcribedRow), let json = String(data: data, encoding: .utf8) {
    expect(!json.contains("cancelled"), "transcribed row: the flag is gone from the file")
}

// HistoryEntry: retention (12 hours for text, 5 minutes for recordings)
let day: TimeInterval = 12 * 60 * 60
let fiveMinutes: TimeInterval = 5 * 60
func fate(_ entry: HistoryEntry, age: TimeInterval) -> HistoryEntry.Fate {
    entry.fate(now: entry.date.addingTimeInterval(age), retention: day, audioRetention: fiveMinutes)
}
var normalRow = cancelledRow
normalRow.cancelled = nil
normalRow.error = nil
normalRow.text = "Hello"
var failedRow = cancelledRow
failedRow.cancelled = nil
failedRow.error = "Didn't catch anything."
var textOnlyRow = normalRow
textOnlyRow.audioFileName = nil
for age in [0.0, 1, 60, 299, 300] {
    expect(fate(cancelledRow, age: age) == .keep, "retention: cancelled row stays for 5 minutes (\(age) s)")
    expect(fate(normalRow, age: age) == .keep, "retention: normal row untouched for 5 minutes (\(age) s)")
    expect(fate(failedRow, age: age) == .keep, "retention: failed row untouched for 5 minutes (\(age) s)")
}
for age in [300.5, 301, 600, 3600, day - 1, day] {
    expect(fate(cancelledRow, age: age) == .remove, "retention: cancelled row goes with its recording (\(age) s)")
    expect(fate(normalRow, age: age) == .dropAudio, "retention: normal row keeps its text, loses the recording (\(age) s)")
    expect(fate(failedRow, age: age) == .dropAudio, "retention: failed row loses the recording only (\(age) s)")
    expect(fate(textOnlyRow, age: age) == .keep, "retention: a row with no recording is left alone (\(age) s)")
    expect(fate(transcribedRow, age: age) == .dropAudio, "retention: a cancelled row that was transcribed keeps its text (\(age) s)")
}
for row in [cancelledRow, normalRow, failedRow, textOnlyRow, transcribedRow] {
    expect(fate(row, age: day + 1) == .remove, "retention: everything goes after 12 hours")
    expect(fate(row, age: -60) == .keep, "retention: a clock that went backwards removes nothing")
}

// Cancel File Transcription: a cancelled file never becomes a transcript, whichever part the engine was on.
struct EngineDown: Error {}
final class PartLog: @unchecked Sendable {
    private let lock = NSLock()
    private var startedParts: [Int] = [], progressCalls: [String] = []
    func start(_ part: Int) { lock.lock(); startedParts.append(part); lock.unlock() }
    func progress(_ done: Int, _ total: Int) { lock.lock(); progressCalls.append("\(done)/\(total)"); lock.unlock() }
    var started: [Int] { lock.lock(); defer { lock.unlock() }; return startedParts }
    var progressed: [String] { lock.lock(); defer { lock.unlock() }; return progressCalls }
}
enum FileEnd: Equatable { case transcript([String]), cancelled, failed }
/// Transcribes `partCount` parts with a fake engine; Cancel is clicked while part `cancelDuring` is with the
/// engine, which then finishes that part anyway (`engineThrows`: or reports its own error, as a stopped one does).
func runFile(partCount: Int, cancelDuring: Int? = nil, engineThrows: Bool = false, failAt: Int? = nil) async -> (FileEnd, PartLog) {
    let ranges = (0..<partCount).map { $0 * 10..<($0 + 1) * 10 }
    let log = PartLog()
    let task = Task { () -> FileEnd in
        do {
            let texts = try await AudioChunker.transcribeParts(ranges, progress: { done, total in log.progress(done, total) }) { range -> String in
                let part = range.lowerBound / 10
                log.start(part)
                if part == failAt { throw EngineDown() }
                if part == cancelDuring {
                    while !Task.isCancelled { await Task.yield() }  // the engine keeps working until Cancel arrives
                    if engineThrows { throw EngineDown() }
                }
                return "part \(part)"
            }
            return .transcript(texts)
        } catch is CancellationError {
            return .cancelled
        } catch {
            return .failed
        }
    }
    if let cancelDuring {
        while !log.started.contains(cancelDuring) { await Task.yield() }
        task.cancel()
    }
    let end = await task.value
    return (end, log)
}

var (fileEnd, fileLog) = await runFile(partCount: 1)
expect(fileEnd == .transcript(["part 0"]), "file: a short file left alone is transcribed")
expect(fileLog.progressed.isEmpty, "file: a single-part file shows no part count")
(fileEnd, fileLog) = await runFile(partCount: 3)
expect(fileEnd == .transcript(["part 0", "part 1", "part 2"]), "file: a long file left alone gives every part, in order")
expect(fileLog.progressed == ["0/3", "1/3", "2/3"], "file: progress before each part")
(fileEnd, fileLog) = await runFile(partCount: 1, cancelDuring: 0)
expect(fileEnd == .cancelled, "cancel: a single-part file (the 68 s one) gives no transcript even though the engine finished it")
(fileEnd, fileLog) = await runFile(partCount: 1, cancelDuring: 0, engineThrows: true)
expect(fileEnd == .cancelled, "cancel: an engine that stops with its own error still counts as cancelled, not failed")
(fileEnd, fileLog) = await runFile(partCount: 3, cancelDuring: 0)
expect(fileEnd == .cancelled, "cancel: during the first part of three")
expect(fileLog.started == [0], "cancel: the parts after the cancelled one never start")
expect(fileLog.progressed == ["0/3"], "cancel: no progress for parts that never start")
(fileEnd, fileLog) = await runFile(partCount: 3, cancelDuring: 1)
expect(fileEnd == .cancelled && fileLog.started == [0, 1], "cancel: during the middle part")
(fileEnd, fileLog) = await runFile(partCount: 3, cancelDuring: 2)
expect(fileEnd == .cancelled, "cancel: during the last part gives no transcript")
(fileEnd, fileLog) = await runFile(partCount: 3, cancelDuring: 2, engineThrows: true)
expect(fileEnd == .cancelled, "cancel: during the last part, engine stopped with an error")
(fileEnd, fileLog) = await runFile(partCount: 3, failAt: 1)
expect(fileEnd == .failed && fileLog.started == [0, 1], "file: an engine failure without Cancel is still a failure")
let cancelledFirst = Task { () -> Bool in
    while !Task.isCancelled { await Task.yield() }
    do { _ = try await AudioChunker.transcribeParts([0..<10]) { _ in "text" }; return false } catch { return error is CancellationError }
}
cancelledFirst.cancel()
expect(await cancelledFirst.value, "cancel: before the first part starts, the engine is never asked")
expect(((try? await AudioChunker.transcribeParts([Range<Int>]()) { _ in "text" }) ?? ["x"]).isEmpty, "file: no parts, no texts")

// History Transcribe / Retry: Esc while it runs
/// Retries with a fake engine. `escDuring`: Esc arrives while the engine works, which then finishes anyway
/// (`engineThrows`: or stops with its own error, as the local model does).
func runRetry(text: String = "Ship it on Friday.", escDuring: Bool = false, engineThrows: Bool = false) async -> HistoryEntry.RetryEnd {
    let started = PartLog()
    let task = Task { () -> HistoryEntry.RetryEnd in
        await HistoryEntry.retryEnd {
            started.start(0)
            if escDuring {
                while !Task.isCancelled { await Task.yield() }
            }
            if engineThrows { throw EngineDown() }
            return HistoryEntry.RetryText(text: text, rawText: text.lowercased(), engine: "Whisper Best (local)", details: nil)
        }
    }
    if escDuring {
        while started.started.isEmpty { await Task.yield() }
        task.cancel()
    }
    return await task.value
}
let retryNow = Date(timeIntervalSince1970: 1_800_000_500)
let retried = HistoryEntry.RetryText(text: "Ship it on Friday.", rawText: "ship it on friday.", engine: "Whisper Best (local)", details: nil)
let pastedRow = HistoryEntry(id: UUID(), date: cancelDate, text: "Old text", rawText: "old text", engine: "Whisper Tiny (local)",
                           durationSeconds: 12, audioFileName: "done.wav")
let timedOutRow = HistoryEntry(id: UUID(), date: cancelDate, text: "", rawText: "", engine: "OpenAI", durationSeconds: 12,
                             audioFileName: "failed.wav", error: "The request timed out.")

var retryEnd = await runRetry()
expect(retryEnd == .transcribed(retried), "retry: left alone, it gives the transcript")
retryEnd = await runRetry(escDuring: true)
expect(retryEnd == .cancelled, "retry: Esc while it runs gives no transcript even though the engine finished")
retryEnd = await runRetry(escDuring: true, engineThrows: true)
expect(retryEnd == .cancelled, "retry: Esc with an engine that stops with its own error is cancelled, not failed")
retryEnd = await runRetry(engineThrows: true)
if case .failed = retryEnd {} else { expect(false, "retry: an engine failure without Esc is still a failure") }
retryEnd = await runRetry(text: "Thanks for watching.")
expect(retryEnd == .nothingHeard, "retry: a hallucinated transcript counts as nothing heard")
retryEnd = await runRetry(text: "Thanks for watching.", escDuring: true)
expect(retryEnd == .cancelled, "retry: Esc wins over nothing heard")
let preCancelled = Task { () -> HistoryEntry.RetryEnd in
    while !Task.isCancelled { await Task.yield() }
    return await HistoryEntry.retryEnd { retried }
}
preCancelled.cancel()
expect(await preCancelled.value == .cancelled, "retry: Esc before the engine answers")

// Esc leaves every kind of row, and the clipboard, exactly as they were.
for row in [cancelledRow, pastedRow, timedOutRow] {
    let after = row.afterRetry(.cancelled, now: retryNow)
    expect(after.entry == nil, "retry cancelled: the row is not rewritten (\(row.audioFileName ?? ""))")
    expect(after.clipboard == nil, "retry cancelled: nothing goes to the clipboard (\(row.audioFileName ?? ""))")
}
// A cancelled dictation whose Transcribe was itself cancelled is still a Transcribe row, and can be done later.
let stillCancelled = cancelledRow.afterRetry(.cancelled, now: retryNow).entry ?? cancelledRow
expect(stillCancelled == cancelledRow && stillCancelled.cancelled == true && stillCancelled.audioFileName != nil,
       "retry cancelled: a cancelled dictation keeps its recording and its Transcribe button")
expect(stillCancelled.fate(now: cancelDate.addingTimeInterval(60), retention: 43_200, audioRetention: 300) == .keep,
       "retry cancelled: the row stays for the rest of its five minutes")
let later = stillCancelled.afterRetry(.transcribed(retried), now: retryNow)
expect(later.clipboard ?? "", "Ship it on Friday.", "transcribe after a cancelled one: text goes to the clipboard")
expect(later.entry?.text ?? "", "Ship it on Friday.", "transcribe after a cancelled one: the row gets its text")
expect(later.entry?.cancelled == nil && later.entry?.error == nil, "transcribe after a cancelled one: no longer cancelled or failed")
expect(later.entry?.date == retryNow && later.entry?.id == cancelID, "transcribe after a cancelled one: same row, now the newest")
expect(later.entry?.audioFileName == cancelledRow.audioFileName, "transcribe after a cancelled one: recording still attached")
// The other endings are unchanged.
let redone = pastedRow.afterRetry(.transcribed(retried), now: retryNow)
expect(redone.entry?.text ?? "", "Ship it on Friday.", "retry: new text replaces the old")
expect(redone.entry?.engine ?? "", "Whisper Best (local)", "retry: engine updated")
expect(redone.clipboard ?? "", "Ship it on Friday.", "retry: text goes to the clipboard")
let unheard = cancelledRow.afterRetry(.nothingHeard, now: retryNow)
expect(unheard.entry?.error ?? "", "Didn't catch anything.", "retry: nothing heard is shown on the row")
expect(unheard.entry?.cancelled == nil && unheard.clipboard == nil, "retry: nothing heard clears cancelled, leaves the clipboard")
expect(unheard.entry?.date == cancelDate, "retry: nothing heard keeps the row's date")
let broke = pastedRow.afterRetry(.failed("{\"error\":1} Server down"), now: retryNow) { $0.replacingOccurrences(of: "{\"error\":1} ", with: "") }
expect(broke.entry?.error ?? "", "Server down", "retry: a failure is shown in plain words")
expect(broke.entry?.text ?? "", "Old text", "retry: a failure keeps the text the row already had")
expect(broke.clipboard == nil, "retry: a failure leaves the clipboard")

// Esc stays armed for the newest transcription when an older, cancelled one ends late.
var runCounter = RunCounter()
let firstRun = runCounter.begin()
expect(runCounter.isLatest(firstRun), "runs: the only run is the latest")
let secondRun = runCounter.begin()
expect(!runCounter.isLatest(firstRun), "runs: a cancelled run ending late is not the latest, so Esc stays armed")
expect(runCounter.isLatest(secondRun), "runs: the newest run switches Esc off when it ends")

if failures == 0 { print("core tests passed") } else { print("\(failures) failure(s)"); exit(1) }
