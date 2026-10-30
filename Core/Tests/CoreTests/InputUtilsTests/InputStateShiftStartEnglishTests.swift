import Core
import KanaKanjiConverterModule
import Testing

// フォーク拡張: 打ち始めのShift+英字を確定まで英字のまま入力する挙動の回帰テスト

private func makeKeyEvent(_ character: String, modifiers: KeyEventCore.ModifierFlag, keyCode: UInt16) -> KeyEventCore {
    KeyEventCore(
        modifierFlags: modifiers,
        characters: character,
        charactersIgnoringModifiers: character.lowercased(),
        keyCode: keyCode
    )
}

private func runEvent(
    _ state: InputState,
    _ event: KeyEventCore,
    inputLanguage: InputLanguage,
    enableShiftStartEnglish: Bool = true
) -> (ClientAction, ClientActionCallback) {
    let userAction = UserAction.getUserAction(eventCore: event, inputLanguage: inputLanguage)
    return state.event(
        eventCore: event,
        userAction: userAction,
        inputLanguage: inputLanguage,
        liveConversionEnabled: true,
        enableDebugWindow: false,
        enableSuggestion: false,
        enableShiftStartEnglish: enableShiftStartEnglish
    )
}

private let shiftA = makeKeyEvent("A", modifiers: [.shift], keyCode: 0)
private let plainA = makeKeyEvent("a", modifiers: [], keyCode: 0)

@Suite("Shift+英字で始めた入力を英字のまま扱う")
struct InputStateShiftStartEnglishTests {
    @Test func shiftLetterAtStartEntersTemporaryEnglish() {
        let (action, callback) = runEvent(.none, shiftA, inputLanguage: .japanese)
        guard case .enterTemporaryEnglishAndAppendToMarkedText(let text) = action else {
            Issue.record("Expected enterTemporaryEnglishAndAppendToMarkedText, got \(action)")
            return
        }
        #expect(text == "A")
        guard case .transition(.composing) = callback else {
            Issue.record("Expected transition(.composing), got \(callback)")
            return
        }
    }

    @Test func shiftLetterAtStartIsIgnoredWhenDisabled() {
        let (action, _) = runEvent(.none, shiftA, inputLanguage: .japanese, enableShiftStartEnglish: false)
        guard case .appendPieceToMarkedText = action else {
            Issue.record("Expected appendPieceToMarkedText, got \(action)")
            return
        }
    }

    @Test func letterWithoutShiftAtStartStaysJapanese() {
        let (action, _) = runEvent(.none, plainA, inputLanguage: .japanese)
        guard case .appendPieceToMarkedText = action else {
            Issue.record("Expected appendPieceToMarkedText, got \(action)")
            return
        }
    }

    @Test func shiftSymbolAtStartStaysJapanese() {
        // Shift+1 は「!」であり英字ではないので、従来どおり日本語入力として扱う
        let shiftOne = makeKeyEvent("!", modifiers: [.shift], keyCode: 18)
        let (action, _) = runEvent(.none, shiftOne, inputLanguage: .japanese)
        guard case .appendPieceToMarkedText = action else {
            Issue.record("Expected appendPieceToMarkedText, got \(action)")
            return
        }
    }

    @Test func shiftWithOtherModifiersAtStartStaysJapanese() {
        let event = makeKeyEvent("A", modifiers: [.shift, .option], keyCode: 0)
        let (action, _) = InputState.none.event(
            eventCore: event,
            userAction: .input([.key(intention: nil, input: "A", modifiers: [])]),
            inputLanguage: .japanese,
            liveConversionEnabled: true,
            enableDebugWindow: false,
            enableSuggestion: false,
            enableShiftStartEnglish: true
        )
        guard case .appendPieceToMarkedText = action else {
            Issue.record("Expected appendPieceToMarkedText, got \(action)")
            return
        }
    }

    @Test func shiftLetterWhileComposingKeepsExistingBehavior() {
        // 打っている途中のShift+英字は従来どおり
        let (action, callback) = runEvent(.composing, shiftA, inputLanguage: .japanese)
        guard case .appendPieceToMarkedText = action else {
            Issue.record("Expected appendPieceToMarkedText, got \(action)")
            return
        }
        guard case .fallthrough = callback else {
            Issue.record("Expected fallthrough, got \(callback)")
            return
        }
    }

    @Test func shiftLetterInEnglishModeInsertsDirectly() {
        // 英数キーなどで明示的に英語モードにした場合の挙動は変えない
        let (action, _) = runEvent(.none, shiftA, inputLanguage: .english)
        guard case .insertWithoutMarkedText(let text) = action else {
            Issue.record("Expected insertWithoutMarkedText, got \(action)")
            return
        }
        #expect(text == "A")
    }

    @Test func followingKeysUseEnglishComposingBehavior() {
        // 一時的な英字入力中は入力言語を英語として扱うので、後続のキーは英字のまま追加される
        let (letterAction, _) = runEvent(.composing, makeKeyEvent("p", modifiers: [], keyCode: 35), inputLanguage: .english)
        guard case .appendPieceToMarkedText(let pieces) = letterAction else {
            Issue.record("Expected appendPieceToMarkedText, got \(letterAction)")
            return
        }
        #expect(pieces.inputString(preferIntention: true) == "p")

        let spaceEvent = KeyEventCore(modifierFlags: [], characters: " ", charactersIgnoringModifiers: " ", keyCode: 49)
        let (spaceAction, _) = runEvent(.composing, spaceEvent, inputLanguage: .english)
        guard case .appendToMarkedText(let space) = spaceAction else {
            Issue.record("Expected appendToMarkedText, got \(spaceAction)")
            return
        }
        #expect(space == " ")

        let enterEvent = KeyEventCore(modifierFlags: [], characters: "\r", charactersIgnoringModifiers: "\r", keyCode: 0x24)
        let (enterAction, enterCallback) = runEvent(.composing, enterEvent, inputLanguage: .english)
        guard case .commitMarkedText = enterAction else {
            Issue.record("Expected commitMarkedText, got \(enterAction)")
            return
        }
        guard case .transition(.none) = enterCallback else {
            Issue.record("Expected transition(.none), got \(enterCallback)")
            return
        }
    }
}
