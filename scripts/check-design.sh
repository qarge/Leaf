#!/bin/sh
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Copyright (c) 2026 qarge
#
# Reports what breaks a rule of docs/standards/ that a script can check: literal visual values where
# DESIGN_SYSTEM.md §2 gives a token, code patterns CONVENTIONS.md rules out, and UI words against DESIGN_SYSTEM.md §4.
# Each finding names its rule (DS-n.m or CV-n.m), and the summary counts them per rule. The other rules are checked
# by reading. A value named as a `static let` or `static var` passes: DS-1.5 lets a component name its own geometry.
# Fails when there is a finding.
set -eu
cd "$(dirname "$0")/.."
/usr/bin/python3 - <<'PY'
import json, plistlib, re, subprocess
from pathlib import Path

listed = subprocess.run(
    ["git", "ls-files", "--cached", "--others", "--exclude-standard", "*.swift"],
    capture_output=True, text=True, check=True).stdout.split()
SWIFT = sorted(
    f for f in set(listed)
    if Path(f).exists() and f != "Sources/Editor/EmojiData.swift"
    and (f.split("/")[0] in ("App", "Sources", "Tests", "UITests") or f == "Package.swift"))
TOKENS = {"App/Look.swift", "Sources/Editor/EditorLook.swift"}

def app(f): return f.startswith("App/")
def editor(f): return f.startswith("Sources/Editor/")
def look(f): return (app(f) or editor(f)) and f not in TOKENS
def tests(f): return f.startswith("Tests/")
def ui_tests(f): return f.startswith("UITests/")
def everywhere(f): return True
def outside(*paths): return lambda f: f not in paths
def app_outside(*paths): return lambda f: app(f) and f not in paths

class Line:
    def __init__(self, number, raw, in_multiline_string):
        self.number, self.raw = number, raw
        self.code, self.comment = ("", "") if in_multiline_string else split(raw)
        self.blank = STRING.sub('""', self.code)  # the code with every string literal emptied

STRING = re.compile(r'"(?:[^"\\]|\\.)*"')

def split(line):
    """A line's code, string literals kept, and its comment."""
    inside, i = False, 0
    while i < len(line):
        if inside:
            if line[i] == "\\": i += 1
            elif line[i] == '"': inside = False
        elif line[i] == '"': inside = True
        elif line.startswith("//", i): return line[:i], line[i + 2:]
        i += 1
    return line, ""

FILES = {}
for f in SWIFT:
    lines, multiline = [], False
    for number, raw in enumerate(Path(f).read_text().split("\n"), 1):
        lines.append(Line(number, raw, multiline and '"""' not in raw))
        if raw.count('"""') % 2: multiline = not multiline
    FILES[f] = lines

def file_with(pattern):
    found = [f for f, lines in FILES.items() if any(re.search(pattern, l.code) for l in lines)]
    return found[0] if found else None

LOG_FILE = file_with(r"^enum Log\b")
PREFERENCES_FILE = file_with(r"^enum Preferences\b")
ALERTS_FILE = file_with(r"\bfunc presentAlert\b")

findings = []
def report(path, number, rule_id, message, text=""):
    findings.append((path, number, rule_id, message, text.strip()[:90]))

# A nonzero number literal, and one that is neither 0 nor 1 (1 as an identity is allowed, DS-1.5).
NZ = r"(?<![\w.])(?:[1-9]\d*(?:\.\d+)?|0?\.\d*[1-9]\d*)(?![\w.])"
NOT_ONE = r"(?<![\w.])(?!1(?:\.0+)?(?![\w.]))(?:[1-9]\d*(?:\.\d+)?|0?\.\d*[1-9]\d*)(?![\w.])"
FRACTION = r"(?<![\w.])0?\.\d*[1-9]\d*(?![\w.])"
NAMED = re.compile(r"^\s*(?:@\w+\s+)*(?:(?:private|fileprivate|internal|public|nonisolated)\s+)*static\s+(?:let|var)\b")
COLORS = "red|orange|yellow|green|mint|teal|cyan|blue|indigo|purple|pink|brown|gray|black|white|secondary|tertiary"

# (rule, message, pattern, files, part of the line). Look rules skip named constants (NAMED).
RULES = [
    # The look: DESIGN_SYSTEM.md §1 and §2.
    ("DS-1.2", "a stock control; use the components of §3",
     r"(?<![\w.])(?<!enum )(?<!struct )(?<!class )(?:Picker|Form|Stepper|DatePicker|ColorPicker|Menu)\s*[({]"
     r"|\.(?:popover|contextMenu|sheet|alert|confirmationDialog|fileImporter|fileExporter)\s*[({]", app, "blank"),
    ("DS-1.6", "a stock switch outside SoftToggle", r"(?<![\w.])Toggle\s*\(", app_outside("App/SoftToggle.swift"),
     "blank"),
    ("DS-1.6", "a stock slider outside SoftSlider", r"(?<![\w.])Slider\s*\(", app_outside("App/SoftSlider.swift"),
     "blank"),
    ("DS-1.6", "a stock text field outside SoftField or NumberField", r"(?<![\w.])(?:TextField|SecureField)\s*\(",
     app_outside("App/SoftField.swift", "App/NumberField.swift"), "blank"),
    ("DS-1.6", "a stock text editor outside TextArea", r"(?<![\w.])TextEditor\s*\(", app_outside("App/TextArea.swift"),
     "blank"),
    ("DS-1.5", "a literal size, position or effect; use a Look size or a named constant of the component",
     rf"\b(?:CGSize|NSSize|CGRect|NSRect|CGPoint|NSPoint)\([^)]*:\s*-?{NZ}|\binsetBy\([^)]*:\s*-?{NZ}"
     rf"|\boffsetBy\([^)]*:\s*-?{NZ}|\b(?:constant|equalToConstant):\s*-?{NZ}|\.offset\([^()]*\b[xy]:\s*-?{NZ}"
     rf"|\.scaleEffect\([^()]*?{NOT_ONE}|\.rotationEffect\(\.degrees\(\s*-?{NZ}|\.blur\(radius:\s*{NZ}"
     rf"|\.brightness\(\s*-?{NZ}", look, "blank"),
    ("DS-2.1", "a literal spacing or padding; use Look.Space or Look.Inset",
     rf"\b(?:spacing|horizontalSpacing|verticalSpacing)\s*[:=]\s*{NZ}|\.padding\([^()]*?-?{NZ}\s*\)"
     rf"|\bEdgeInsets\([^)]*:\s*-?{NZ}", look, "blank"),
    ("DS-2.3", "a literal corner radius; use Look.Radius (EditorLook.Radius in the editor)",
     rf"\b(?:cornerRadius|cornerWidth|cornerHeight|xRadius|yRadius)\s*[:=]\s*{NZ}|Mask\(radius:\s*{NZ}", look,
     "blank"),
    ("DS-2.4", "a literal font size; use Font.leaf… (EditorLook in the editor)",
     rf"\.system\(\s*size:\s*{NZ}|\bofSize:\s*{NZ}", look, "blank"),
    ("DS-2.4", "a system text style; use Font.leaf…",
     r"\.font\(\s*\.(?:largeTitle|title[23]?|headline|subheadline|body|callout|caption2?|footnote)\b", look, "blank"),
    ("DS-2.4", "a weight other than semibold on a token", r"\.(?:fontWeight|weight)\(\s*\.(?!semibold\b)\w+|\.bold\(\)",
     look, "blank"),
    ("DS-2.5", "a system colour or tone; use a Look colour",
     rf"(?<![\w.])(?:Color|NSColor)?\.(?:{COLORS})\b(?!\s*:|\.set(?:Stroke|Fill)?\()", look, "blank"),
    ("DS-2.5", "an AppKit colour in a view; use a Look colour", r"\bNSColor\.(?!clear\b|black\.set)\w+|\bnsColor:\s*\.\w+",
     app_outside("App/Look.swift"), "blank"),
    ("DS-2.5", "a colour from numbers; colours are named in Look",
     r"\b(?:Color|NSColor|CGColor)\(\s*(?:red|white|gray|hue|srgbRed|calibratedRed|calibratedWhite|genericGray)\s*:[^)]*\d",
     look, "blank"),
    ("DS-2.5", "a literal opacity; opacities live inside the colour tokens",
     rf"\.opacity\([^()]*?{FRACTION}|\bwithAlphaComponent\(\s*{FRACTION}|\balpha:\s*{FRACTION}", look, "blank"),
    ("DS-2.5", "Look.mint or Look.teal in a control; use Look.brand or Look.accent", r"\bLook\.(?:mint|teal)\b",
     outside("App/Look.swift"), "blank"),
    ("DS-2.9", "a literal shadow; use Look.Shadow or the soft UI's surfaces",
     rf"\.(?:shadow|inner|drop)\(.*?\bradius:\s*{NZ}|\bshadow(?:Radius|BlurRadius|Opacity)\s*=\s*{NZ}", look,
     "blank"),
    ("DS-2.13", "a literal line width; use Look.Stroke (EditorLook.Stroke in the editor)",
     rf"\b(?:lineWidth|setLineWidth|borderWidth)\b\s*[:=(]\s*{NZ}|\.border\([^)]*width:\s*{NZ}", look, "blank"),
    ("DS-2.14", "a curve the design system does not use; ease out, ease in or snappy",
     r"\.(?:spring|bouncy|smooth|interpolatingSpring|interactiveSpring|easeInOut|linear|timingCurve)\b(?!\s*:)"
     r"|\beaseInEaseOut\b", look, "blank"),
    ("DS-2.15", "a literal duration; use Look.Motion", rf"\b(?:duration|delay)\s*[:=(]\s*{NZ}", look, "blank"),
    ("DS-2.15", "the default animation, a spring; use Look.Motion",
     r"\bwithAnimation\s*(?:\{|\(\s*\))|\.animation\(\s*\.default\b|\bAnimation\.default\b", look, "blank"),
    ("DS-2.15", "an inline transition; use Look.Motion or a named one of the component",
     r"\.transition\(\s*(?:AnyTransition)?\.(?:opacity|move|offset|scale|slide|push|identity|asymmetric|modifier"
     r"|blurReplace|symbolEffect)\b", look, "blank"),
    ("DS-2.16", "an SF Symbols replace effect; a changing icon is an InkSymbol",
     r"\.symbolEffect\(\s*\.replace|\bcontentTransition\(\s*\.symbolEffect", look, "blank"),
    ("DS-2.18", "a literal frame size; use a Look size or a named constant of the component",
     rf"\.frame\([^)]*\b(?:width|height):\s*{NZ}|\b(?:min|max|ideal)(?:Width|Height):\s*{NZ}", look, "blank"),
    # DS-3.21 is about menus: the menu bar's file, and the lines that make a menu item or a menu's choice elsewhere.
    ("DS-3.21", "the gear symbol in a menu; Settings show Leaf's nut, NSImage.settingsNut",
     r'"gear(?:shape)?(?:\.[\w.]+)?"', lambda f: f == "App/AppDelegate.swift", "code"),
    ("DS-3.21", "the gear symbol in a menu; Settings show Leaf's nut, NSImage.settingsNut",
     r'(?:\b(?:Item|Choice|NSMenuItem)\(|\.init\(\s*(?:title|value):).*"gear(?:shape)?(?:\.[\w.]+)?"', app, "code"),
    ("DS-3.22", "an empty symbol name; an item without an icon has a nil image", r'systemImage:\s*""', app, "code"),
    ("DS-3.24", "the system's accent or teal in the editor; it follows Leaf's accent (code and callouts keep theirs)",
     r"^(?!\s*case\b|.*\bvar accent = ).*\b(?:systemTeal|controlAccentColor)\b", look, "blank"),
    # Code: CONVENTIONS.md.
    ("CV-2.2", "MARK with a dash; write // MARK: Title", r"MARK:\s*-", everywhere, "comment"),
    ("CV-3.2", "isActive; the word is staysPressed", r"(?<![\w.])isActive\s*:", everywhere, "blank"),
    ("CV-3.2", "an SF Symbol parameter is systemImage", r"\b(?:var|let)\s+(?:icon|symbol|systemName)\s*:\s*String\b",
     everywhere, "blank"),
    ("CV-3.2", "close(); the method that closes it is dismiss()", r"^(?!.*\boverride\b).*\bfunc\s+close\s*\(\s*\)",
     everywhere, "blank"),
    ("CV-3.3", "a type that shadows a system name, or a nested Model",
     r"\b(?:enum|struct|class|typealias|protocol|actor)\s+(?:Menu|Result|Error|Text|Image|Color|Font|Button|Label|View"
     r"|Task|Data|URL|Notification|Timer|Group|Section|Link|Shape|Animation|Window|Scene|Layout|Model)\b",
     everywhere, "blank"),
    ("CV-3.5", "refresh(); a read again is reload()", r"\bfunc\s+refresh\s*\(\s*\)", everywhere, "blank"),
    ("CV-3.6", "a position that picks a line is labelled inLineAt:", r"\b(?:forLineAt|ofLineAt|fenceLine)\s*:",
     everywhere, "blank"),
    ("CV-5.2", "an error is an enum …Error", r"\bstruct\s+\w+\s*:[^{]*\bError\b", everywhere, "blank"),
    ("CV-5.4", "an error matched after a general catch; catch the case or the type",
     r"\berror\s+is\b|\bcase\s+[^=]+=\s*error\b", everywhere, "blank"),
    ("CV-6.5", "an alert run by hand; go through presentAlert",
     r"\bbeginSheetModal\b|\b\w*[aA]lert\w*\.runModal\(", outside(ALERTS_FILE), "blank"),
    ("CV-6.5", "NSApp.hide hides the notes' own windows; activate lastOtherApp", r"\bNSApp\.hide\(", everywhere,
     "blank"),
    ("CV-7.2", "Task.detached; work off the main thread is a @concurrent nonisolated func", r"\bTask\.detached\b",
     everywhere, "blank"),
    ("CV-7.3", "asyncAfter or a scheduled timer; Task.sleep, or a Timer added in .common mode",
     r"\basyncAfter\b|\bscheduledTimer\b|\bforMode:\s*\.default\b", everywhere, "blank"),
    ("CV-7.3", "RunLoop.main.perform is for presentAlert and SheetPanel.releaseKeys only",
     r"\bRunLoop\.main\.perform\b", outside(ALERTS_FILE, "App/SheetPanel.swift"), "blank"),
    ("CV-7.5", "an observer whose token is thrown away, or one with a selector",
     r"^\s*(?:_\s*=\s*)?[\w.]+\.addObserver\(\s*forName:|\baddObserver\(\s*self\s*,\s*selector:", everywhere,
     "blank"),
    ("CV-7.8", "NSLock; use OSAllocatedUnfairLock", r"\bNS(?:Recursive)?Lock\b", everywhere, "blank"),
    ("CV-8.1", "a log in a package module; only the app logs", r"\b(?:Logger|OSLog|os_log|NSLog)\b",
     lambda f: f.startswith("Sources/"), "blank"),
    ("CV-8.2", "a Logger outside enum Log", r"\bLogger\(", lambda f: app(f) and f != LOG_FILE, "blank"),
    ("CV-8.2", "a logger outside the subsystem Leaf and the categories of §8",
     r'\bsubsystem:\s*"(?!Leaf")|\bLogger\(.*category:\s*"(?!(?:Storage|Sheet|Reminders|Spotlight|Encryption|Backups'
     r'|App)")', app, "code"),
    ("CV-8.3", 'a failure logged without "Could not <verb> <object>: <error>"',
     r'\bLog\.\w+\.error\(\s*"(?!Could not )',
     everywhere, "code"),
    ("CV-8.3", "a log level outside error, notice, info and debug, or String(describing: error)",
     r"\bLog\.\w+\.(?:warning|fault|critical|trace|log)\(|\bString\(describing:\s*error\b", everywhere, "blank"),
    ("CV-8.4", "an error, path, name or text logged as public",
     r"\\\([^)]*\b(?:error|path|url|name|title|text|description|code)\b[^)]*privacy:\s*\.public", everywhere, "code"),
    ("CV-8.5", "print outside LeafCrashWriter and the performance tests", r"(?<![\w.])print\(",
     lambda f: not f.startswith("Sources/LeafCrashWriter/") and "PerformanceTests" not in f, "blank"),
    ("CV-9.3", "a source not in the forms of CV-9.3",
     r"\(review\)|^\s*/?\s*(?:Audit|Review)\s+[A-Z]+-\d+:|owner['’]s (?:choice|report|request|word) of\b", everywhere,
     "comment"),
    ("CV-9.3", "a source inside an #expect message", r'#expect\(.*"[^"]*\b(?:Review|Audit|review|audit)\b', tests,
     "code"),
    ("CV-9.4", "TODO or FIXME; a deliberate shortcut is a // ponytail: note", r"\b(?:TODO|FIXME)\b", everywhere,
     "comment"),
    ("CV-10.4", "a settings key or a testing argument written out; use Preferences",
     r'@AppStorage\(\s*"|"(?:resetTestingSettings|testingLinks|recoveryFolderPath)"',
     lambda f: f != PREFERENCES_FILE and not ui_tests(f), "code"),
    ("CV-10.4", "a setting read outside Preferences", r"\bUserDefaults\b(?!\.didChangeNotification)", lambda f: app(f) and f != PREFERENCES_FILE,
     "blank"),
    ("CV-10.5", "a frontmatter key written out; use the constants beside NoteStore.ownKeys",
     r'^(?!.*\bstatic\s+let\b).*"(?:id|created|pinned|color|archived)"',
     lambda f: f in ("Sources/LeafCore/NoteStore.swift", "Sources/LeafCore/NoteSummary.swift",
                     "Sources/LeafCore/SelfDelete.swift"), "code"),
    ("CV-10.7", "a coordinate space named by a literal; use a static let of the view",
     r'\.coordinateSpace\(\s*(?:name:\s*)?"|\.named\(\s*"', everywhere, "code"),
    ("CV-11.3", "Binding(get:set:) in a view; the model offers the binding", r"\bBinding\(\s*(?:get:|$)",
     lambda f: app(f) and not f.endswith("Model.swift"), "blank"),
    ("CV-11.3", "the accent model read outside Look and GradientSwatches", r"\b(?:Accent|AccentModel)\.shared\b",
     outside("App/Look.swift", "App/GradientSwatches.swift"), "blank"),
    ("CV-11.6", "focus asked in the same pass; ask on the next pass", r"\.onAppear\s*\{\s*[\w.$]*[fF]ocus\w*\s*=",
     everywhere, "blank"),
    ("CV-11.7", "a key code as a number, or Esc outside .onExitCommand",
     r"\bkeyCode\s*(?:==|!=)\s*\d|\.onKeyPress\(\s*\.escape", everywhere, "blank"),
    ("CV-11.8", "a local event monitor outside MenuEvents", r"\baddLocalMonitorForEvents\b", outside("App/Menus.swift"),
     "blank"),
    ("CV-11.10", "Binding.animation; animate in the action or with .animation(_:value:)", r"\$[\w.]+\.animation\(",
     everywhere, "blank"),
    ("CV-12.1", "LocalizedStringKey(String(localized:))", r"\bLocalizedStringKey\(\s*String\(localized:", everywhere,
     "blank"),
    ("CV-12.3", "a sentence glued from pieces, or a key from a runtime string",
     r"\bText\([^)]*\)\s*\+\s*Text\(|\bLocalizedStringKey\(\s*[a-z]\w*\s*\)", app, "blank"),
    ("CV-12.3", "a space glued between pieces; a localized format", r'\+\s*" "(?!\w)|(?<!\w)" "\s*\+', app,
     "code"),
    ("CV-13.1", "XCTest in a package test; use Swift Testing", r"^import XCTest\b", tests, "blank"),
    ("CV-13.2", "a suite with a display name, or a class", r'@Suite\(\s*"|^(?:final\s+)?class\s+\w+Tests\b', tests,
     "blank"),
    ("CV-13.3", "a test with a display name or backticks, or named by a negative",
     r'@Test\(\s*"|\bfunc\s+`|\bfunc\s+(?:not|no|nothing)[A-Z]\w*\s*\(', tests, "blank"),
    ("CV-13.4", "random input without SeededGenerator, or tuples cast",
     r"\bSplitMix\w*|\bSystemRandomNumberGenerator\b"
     r"|\.(?:random|shuffled|randomElement)\((?!(?:[^()]|\([^()]*\))*\busing:)|\bas\s+\[\(", tests, "blank"),
    ("CV-13.5", "a wait on the clock in a package test; use eventually or a TestClock",
     r"\bTask\.sleep\b|\bThread\.sleep\b|\busleep\(|\bRunLoop\.(?:main|current)\.run\(|\bfunc\s+settle\(", tests,
     "blank"),
    ("CV-13.5", "a sleep in a UI test, or waitUntil for a non-existence",
     r"\bThread\.sleep\b|\busleep\(|(?<![\w.])sleep\(|\bwaitUntil\b[^{]*\{\s*!", ui_tests, "blank"),
    ("CV-13.6", "a fixed pasteboard name, or a temporary folder outside TemporaryFolder",
     r'NSPasteboard\(\s*name:\s*(?:NSPasteboard\.Name\()?\s*"|\btemporaryDirectory\b',
     lambda f: tests(f) and not f.endswith("/TestSupport.swift"), "code"),
    ("CV-13.7", "a check CV-13.7 rules out",
     r"\breturn\s+#expect\b|#expect\(\s*Bool\(false\)|\bCFAbsoluteTimeGetCurrent\b|\bDispatchTime\.now\b", tests,
     "blank"),
    ("CV-13.7", "XCTAssertTrue on a comparison, or XCTAssertEqual with a Boolean",
     r"\bXCTAssert(?:True|False)\([^,){]*(?:==|!=)|\bXCTAssertEqual\([^)]*,\s*(?:true|false)\s*[,)]", ui_tests,
     "blank"),
    ("CV-14.2", "a bare hasPrefix on a path; use URL.isInside(_:)", r"\.path(?:\([^)]*\))?\.hasPrefix\(", everywhere,
     "blank"),
    ("CV-14.10", "a position clamped by hand; use clamped()", r"\bmin\([^,()]+(?<!\.length),\s*[\w.]*\.length\)",
     editor, "blank"),
    # Listing the families and adding a trait to a font that is there are no other way to a bold face.
    ("CV-14.12", "a font face looked up outside EditorStyle",
     r"\bNSFontManager\b(?!\.shared\.(?:availableFontFamilies\b|convert\())",
     lambda f: editor(f) and f != "Sources/Editor/EditorStyle.swift", "blank"),
    ("CV-14.13", "a span's kind tested by hand; use its is… property",
     r"^(?=.*\bkind\b).*\{\s*true\s*\}\s*else\s*\{\s*false\s*\}",
     everywhere, "blank"),
    ("CV-14.20", "a folder listed with try?; use the module's throwing helper", r"\btry\?\s*[\w.]*contentsOfDirectory",
     everywhere, "blank"),
]
RULES = [(rule_id, message, re.compile(pattern), files, part) for rule_id, message, pattern, files, part in RULES]

# Names the standards retire, and what they become.
RENAMES = {
    "GlassIconButton": ("CV-3.3", "SoftIconButton"), "GlassTextButton": ("CV-3.3", "SoftTextButton"),
    "GlassSegments": ("CV-3.3", "SoftSegments"), "GlassSlider": ("CV-3.3", "SoftSlider"),
    "FontChooser": ("CV-3.3", "FontChooserView"), "BackupList": ("CV-3.3", "BackupListView"),
    "EncryptCard": ("CV-3.3", "EncryptCardView"), "ImportChooser": ("CV-3.3", "ImportChooserView"),
    "StickyTitle": ("CV-3.3", "StickyTitleModel"), "Accent": ("CV-3.3", "AccentModel"),
    "HTML": ("CV-3.4", "HTMLRenderer"), "ChoiceRow": ("DS-3.4", "MenuRow"),
    "WideRecorder": ("DS-3.10", "ShortcutRecorder"), "ImportMessageCapsule": ("DS-3.12", "MessageLine"),
    "PinMark": ("CV-14.18", "TileMark"), "LockMark": ("CV-14.18", "TileMark"),
    "HourglassMark": ("CV-14.18", "TileMark"),
    "isChosen": ("CV-3.2", "isSelected"), "isHere": ("CV-3.2", "isSelected"), "onClose": ("CV-3.2", "onDismiss"),
    "onHide": ("CV-3.2", "onDismiss"), "menuEvent": ("CV-3.2", "decide(_:)"),
    "dropdownDecision": ("CV-3.2", "decide(_:)"), "welcomeWasShown": ("CV-3.7", "isWelcomeShown"),
    "carryOut": ("CV-3.5", "carryOutIntent(_:) or followLink(_:)"), "imageWidth": ("CV-3.5", "pictureWidth"),
}
RENAMED = re.compile(r"(?<![\w.])(" + "|".join(RENAMES) + r")\b")

# A string of values and separators alone, as in "\(current)/\(total)": what a person reads is a localized format.
VALUE = r"\\\((?:[^()\"]|\([^()\"]*\))*\)"
GLUED = re.compile(rf'"{VALUE}(?:[\s,·/–—:]+{VALUE})+"')

LOCALIZED = re.compile(r"\blocalized:|\bText\(|\bLocalizedStringKey\b")

def near_comment(lines, i):
    return lines[i].comment.strip() or (i > 0 and lines[i - 1].comment.strip())

# Not the name AppKit's own delegate method gives its second parameter.
BOOL = re.compile(r"(?<![\w.])(?<!hasVisibleWindows )([a-z]\w*)"
                  r"\s*:\s*(?:Bool\b|Binding<Bool>)(?!\s*[\]>]|\.self)"
                  r"|\b(?:var|let)\s+([a-z]\w*)\s*=\s*(?:true|false)\b")
ASSERTION = re.compile(r"(?:is|has|can|should)(?:[A-Z0-9_]|$)")

def reads_as_assertion(name):
    first = re.match(r"[a-z]+", name).group()
    # A label alone, as in `onGeometryChange(for: Bool.self)`.
    if name in ("for", "of"):
        return True
    return bool(ASSERTION.match(name)) or (first.endswith("s") and first not in ("was", "focus", "this"))

for path, lines in FILES.items():
    in_view_extension = observable = False
    for i, line in enumerate(lines):
        if len(line.raw) > 120 and line.comment:  # a longer line of code is swift-format's
            report(path, line.number, "CV-9.5", f"a line of {len(line.raw)} columns; 120 at most", line.raw)
        # A text field a caller hands to SoftField, which draws it, opens on the line after `SoftField(`.
        in_soft_field = i > 0 and "SoftField(" in lines[i - 1].code
        for rule_id, message, pattern, files, part in RULES:
            if files(path) and pattern.search(getattr(line, part)) and not (
                    rule_id.startswith("DS") and look(path) and NAMED.match(line.code)) and not (
                    in_soft_field and message.startswith("a stock text field")):
                report(path, line.number, rule_id, message, line.raw)
        for match in RENAMED.finditer(line.blank):
            rule_id, new = RENAMES[match.group(1)]
            report(path, line.number, rule_id, f"{match.group(1)} is now {new}", line.raw)
        code = line.blank
        if not code.strip():
            continue
        # CV-3.1: a Boolean reads as an assertion (an override keeps the name it overrides).
        if "override" not in code and "@objc" not in code:
            for match in BOOL.finditer(code):
                name = match.group(1) or match.group(2)
                if not reads_as_assertion(name):
                    report(path, line.number, "CV-3.1", f"the Boolean {name}; is, has, can, should or a verb in -s",
                           line.raw)
        # CV-4.1, CV-7.2, CV-7.8: what needs a comment that says why.
        for pattern, rule_id, what in (
                (r"\bfileprivate\b", "CV-4.1", "fileprivate"),
                (r"\bDispatchQueue\.global\b", "CV-7.2", "DispatchQueue.global"),
                (r"@unchecked\s+Sendable|\bnonisolated\(unsafe\)", "CV-7.8", "an unchecked Sendable")):
            if re.search(pattern, code) and not near_comment(lines, i):
                report(path, line.number, rule_id, f"{what} without a comment that says why", line.raw)
        # CV-7.3: the next pass is asked for with a reason, on the line or in the two above it.
        if re.search(r"\bDispatchQueue\.main\.async\b", code) and not near_comment(lines, i) and not (
                i > 1 and lines[i - 2].comment.strip()):
            report(path, line.number, "CV-7.3", "DispatchQueue.main.async without a comment that says why", line.raw)
        # CV-7.5: an observer spread over lines, its token thrown away or a selector's.
        if re.search(r"\baddObserver\(\s*$", code) and i + 1 < len(lines) and (
                re.match(r"^\s*self\s*,", lines[i + 1].blank)
                or re.match(r"^\s*(?:_\s*=\s*)?[\w.]+\.addObserver\(", code)
                # The token is assigned, passed on, or what a function or a map returns.
                and not re.search(r"[=(\[,]\s*$|->.*\{\s*$|\bmap\s*\{[^}]*$", lines[i - 1].blank)):
            report(path, line.number, "CV-7.5", "an observer whose token is thrown away, or one with a selector",
                   line.raw)
        # CV-7.2: @concurrent and nonisolated both, the attribute perhaps on a line of its own.
        following = lines[i + 1].blank if i + 1 < len(lines) else ""
        if "@concurrent" in code and "nonisolated" not in code and not (
                re.fullmatch(r"\s*(?:@\w+\s*)+", code) and "nonisolated" in following):
            report(path, line.number, "CV-7.2", "@concurrent without nonisolated", line.raw)
        # CV-12.3: a separator glued between pieces.
        if app(path) and (
                re.search(r'(?<!\w)" "\s*$', line.code) and following.lstrip().startswith("+")
                or any(literal in ('", "', '" · "', '" / "') for literal in STRING.findall(line.code))
                or GLUED.search(line.code) and not near_comment(lines, i)
                and not any(LOCALIZED.search(l.code) for l in lines[max(0, i - 1):i + 1])):
            report(path, line.number, "CV-12.3", "a separator glued between pieces; a localized format", line.raw)
        # CV-5.3: a try? has a comment after it or right above it unless it removes Leaf's own leftovers.
        if re.search(r"\btry\?", code) and not near_comment(lines, i) and not re.search(r"\bremove\w*\(", code):
            report(path, line.number, "CV-5.3", "try? without a comment that says why the failure is harmless",
                   line.raw)
        # CV-5.2: an error enum is …Error, Sendable, at the top level.
        error_enum = re.search(r"\benum\s+(\w+)\s*:([^{]*)\bError\b", code)
        if error_enum and (not error_enum.group(1).endswith("Error") or "Sendable" not in code
                           or code.startswith(" ")):
            report(path, line.number, "CV-5.2", "an error is a top-level enum …Error: Error, Sendable", line.raw)
        # CV-5.5: fatalError only in an init(coder:) that is never called.
        if re.search(r"\bfatalError\(", code) and not any(
                "coder" in lines[j].code for j in range(max(0, i - 2), i + 1)):
            report(path, line.number, "CV-5.5", "fatalError outside init(coder:); use preconditionFailure", line.raw)
        # CV-7.1: default isolation is not written again in the app, Editor and EditorTests.
        if (app(path) or editor(path) or path.startswith("Tests/EditorTests/")) and (
                re.search(r"\bTask\s*\{\s*(?:\[[^\]]*\]\s*)?@MainActor\b", code)
                or re.search(r"@MainActor\s+(?:@Observable|(?:final\s+)?class|struct|enum)\b", code)
                or (code.strip() == "@MainActor" and i + 1 < len(lines)
                    and re.search(r"^\s*(?:@\w+\s+)*(?:(?:final|private|public)\s+)*(?:class|struct|enum)\b",
                                  lines[i + 1].blank))):
            report(path, line.number, "CV-7.1", "@MainActor written again where it is the default", line.raw)
        # CV-11.1: a piece of a body is a struct or a computed property, not a function.
        if re.match(r"^extension View\b", code): in_view_extension = True
        if re.search(r"\bfunc\s+(?!makeBody\b|body\b)\w+[^{]*->\s*some\s+View\b", code) and not in_view_extension:
            report(path, line.number, "CV-11.1", "a function that returns some View; a struct or a computed property",
                   line.raw)
        # CV-11.4 inside an @Observable model.
        if re.match(r"^(?:@\w+\s+)*(?:(?:final|private|fileprivate|public)\s+)*(?:class|struct|enum|extension)\b",
                    code):
            observable = "@Observable" in code or (i > 0 and "@Observable" in lines[i - 1].code)
        if observable and re.match(r"^    (?:@\w+\s+)*(?:(?:private|fileprivate)(?:\(set\))?\s+)?var\s+\w+", code):
            ignored = "@ObservationIgnored" in code or "@ObservationIgnored" in lines[i - 1].code
            if re.search(r"\bvar\s+on[A-Z]\w*\s*:", code) and not ignored:
                report(path, line.number, "CV-11.4", "a model's callback is @ObservationIgnored", line.raw)
        # CV-13.10: a test imports its own module @testable, except a test of the public API.
        own_module = re.match(r"Tests/(\w+)Tests/", path)
        if own_module and re.match(rf"^import\s+{own_module.group(1)}\b", code) and not path.endswith(
                ("/LeafLinkTests.swift", "/LinkPolicyTests.swift")):
            report(path, line.number, "CV-13.10", "a plain import of the module under test; @testable import", line.raw)
        # CV-13.2: every suite is a @Suite struct.
        if tests(path) and re.match(r"^struct\s+\w+Tests\b", code) and "@Suite" not in code and not (
                i > 0 and "@Suite" in lines[i - 1].code):
            report(path, line.number, "CV-13.2", "a suite without @Suite", line.raw)
        # CV-13.8: @MainActor goes on the suite, never on one test.
        on_one_test = "func " in code or re.search(r"\bfunc\b|@Test\b", following)
        if tests(path) and not path.startswith("Tests/EditorTests/") and code.startswith("    ") \
                and "@MainActor" in code and on_one_test:
            report(path, line.number, "CV-13.8", "@MainActor on one test; put it on the suite", line.raw)
        if re.match(r"^}", code): in_view_extension = observable = False

# CV-13.5: the shared waits are the exceptions, inside eventually and endUndoGroup, and the seeded moment at which
# CrashRecoveryTests kills the writer.
def inside_shared_wait(path, number):
    if path.endswith("/CrashRecoveryTests.swift"):
        return True
    lines = FILES[path]
    return any(re.search(r"\bfunc\s+(?:eventually|endUndoGroup|waitUntil)\b", lines[j].code)
               for j in range(max(0, number - 6), number))
findings = [f for f in findings if not (f[2] == "CV-13.5" and inside_shared_wait(f[0], f[1]))]

# CV-14: one helper per task, so its tell-tale call is made in one place.
for rule_id, what, pattern, files in (
        ("CV-14.14", "an open panel", r"\bNSOpenPanel\(\)", app),
        ("CV-14.15", "a path shortened with a tilde", r"\babbreviatingWithTildeInPath\b", app)):
    sites = [(p, l) for p, lines in FILES.items() if files(p) for l in lines if re.search(pattern, l.blank)]
    if len(sites) > 1:
        for p, l in sites:
            report(p, l.number, rule_id, f"{what} made in {len(sites)} places; one helper makes it", l.raw)
formatters = {}
for p, lines in FILES.items():
    for l in lines:
        if p.startswith("Sources/LeafCore/") and re.search(r"\b(?:ISO8601)?DateFormatter\(\)", l.blank):
            formatters.setdefault(p, l)
if len(formatters) > 1:
    for p, l in formatters.items():
        report(p, l.number, "CV-14.4", f"date formatters in {len(formatters)} files of LeafCore; one DateStamp", l.raw)

# Words: DESIGN_SYSTEM.md §4 over the catalog, the Services strings and the Apple Events description.
CATALOG = "App/Localizable.xcstrings"
catalog = json.loads(Path(CATALOG).read_text())
catalog_lines = {}
for number, raw in enumerate(Path(CATALOG).read_text().split("\n"), 1):
    key = re.match(r'^    ("(?:[^"\\]|\\.)*")\s*:\s*\{', raw)
    if key: catalog_lines[json.loads(key.group(1))] = number

ENGLISH = [
    ("DS-4.1", "a contraction",
     r"(?i)\b\w+n['’]t\b|\b\w+['’](?:re|ll|ve|m|d)\b|\b(?:it|that|there|what|here|let)['’]s\b"),
    ("DS-4.1", "a straight quote or apostrophe; “ ” and ’", r"['\"]"),
    ("DS-4.1", "a dash in English", r"[—–]|\s-\s"),
    ("DS-4.1", "Russian quotes in English", r"[«»]"),
    ("DS-4.1", "British spelling",
     r"(?i)\b(?:centre[ds]?|colour\w*|behaviour\w*|favourite\w*|grey|licence|cancelled|catalogue"
     r"|\w*(?:organis|customis|initialis|recognis|summaris|synchronis|authoris)\w*)\b"),
    ("DS-4.3", "an error title; Leaf could not <verb> <object>", r"^(?:Could not|Couldn['’]t|Unable to|Failed to)\b"),
    ("DS-4.5", "three dots; the ellipsis is one character, …", r"\.\.\."),
    ("DS-4.8", "a verb DS-4.8 retires; Delete, Restore or Unarchive", r"\b(?:Move to Trash|Move Back|Put [Bb]ack)\b"),
    ("DS-4.9", "a term DS-4.9 retires", r"\b(?:Bin|Every Note)\b"),
]
RUSSIAN = [
    ("DS-4.1", "straight or English quotes in Russian; « »", r"[\"“”„]"),
    ("DS-4.1", "«Вы» with a capital inside a sentence", r"(?<=[а-яё,;:] )(?:Вы|Вас|Вам|Вами|Ваш\w*)\b"),
    ("DS-4.3", "an error title with a subject; «Не удалось <действие>»", r"^Leaf не (?:смог|удалось)"),
    ("DS-4.5", "three dots; the ellipsis is one character, …", r"\.\.\."),
    ("DS-4.9", "a term DS-4.9 retires; «Заметки»", r"Заметки Apple"),
]
ENGLISH = [(r, m, re.compile(p)) for r, m, p in ENGLISH]
RUSSIAN = [(r, m, re.compile(p)) for r, m, p in RUSSIAN]

def check_words(path, number, english, russian):
    for text in english:
        for rule_id, message, pattern in ENGLISH:
            if pattern.search(text): report(path, number, rule_id, message, text)
    for text in russian:
        for rule_id, message, pattern in RUSSIAN:
            if pattern.search(text): report(path, number, rule_id, message, text)

def units(entry, language):
    found = []
    def walk(node):
        if "stringUnit" in node: found.append(node["stringUnit"].get("value", ""))
        for kind in node.get("variations", {}).values():
            for form in kind.values(): walk(form)
    walk(entry.get("localizations", {}).get(language, {}))
    return found

by_case = {}
for key, entry in catalog["strings"].items():
    if entry.get("extractionState") == "stale" or not re.search(r"[A-Za-z]", key):
        continue
    english = units(entry, "en") or [key]
    number = catalog_lines.get(key, 0)
    check_words(CATALOG, number, english, units(entry, "ru") if entry.get("shouldTranslate", True) else [])
    for text in english:
        by_case.setdefault(text.casefold(), set()).add((text, number))
    # CV-12.4: a string of one or two words, or with an argument, has a comment for the translator.
    short = len(re.findall(r"[^\W\d_][\w’'-]*", english[0])) <= 2
    if (short or re.search(r"%(?:\d+\$)?(?:@|l*[dfiu])", english[0])) and not entry.get("comment") \
            and entry.get("shouldTranslate", True):
        report(CATALOG, number, "CV-12.4", "no comment for the translator", english[0])
for texts in by_case.values():
    if len({text for text, _ in texts}) > 1:
        for text, number in sorted(texts):
            report(CATALOG, number, "DS-4.4", "the same words in other capitals elsewhere; one string", text)

def strings_file(path):
    found = {}
    for number, raw in enumerate(Path(path).read_text().split("\n"), 1):
        pair = re.match(r'^\s*"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;', raw)
        if pair: found[pair.group(1)] = (number, pair.group(2))
    return found

for english_file in sorted(Path("App").glob("**/en.lproj/*.strings")):
    russian_file = Path(str(english_file).replace("/en.lproj/", "/ru.lproj/"))
    russian = strings_file(russian_file) if russian_file.exists() else {}
    for key, (number, text) in strings_file(english_file).items():
        check_words(str(english_file), number, [text], [])
        if key in russian:
            check_words(str(russian_file), russian[key][0], [], [russian[key][1]])
        else:
            report(str(english_file), number, "DS-1.7", "no Russian translation", text)
for number, raw in enumerate(Path("project.yml").read_text().split("\n"), 1):
    usage = re.search(r'INFOPLIST_KEY_(NS\w+UsageDescription):\s*"(.*)"', raw)
    if usage:
        check_words("project.yml", number, [usage.group(2)], [])
        translated = any(usage.group(1) in p.read_text(errors="ignore")
                         for p in Path("App").glob("**/ru.lproj/InfoPlist.strings"))
        if not translated:
            report("project.yml", number, "DS-1.7", f"{usage.group(1)} has no Russian translation", usage.group(2))

# DS-3.21: a symbol newer than the oldest macOS Leaf runs on draws nothing there. The system lists when each one came.
SYMBOLS = Path("/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/name_availability.plist")
if SYMBOLS.exists():
    symbols = plistlib.loads(SYMBOLS.read_bytes())
    newer = {name for name, year in symbols["symbols"].items()
             if [int(n) for n in symbols["year_to_release"][year]["macOS"].split(".")] > [15, 0]}
    for path, lines in FILES.items():
        if not look(path): continue
        for line in lines:
            for name in newer.intersection(text.strip('"') for text in STRING.findall(line.code)):
                report(path, line.number, "DS-3.21", "a symbol macOS 15 does not have; use a Look.Symbol", name)

findings = sorted(set(findings))
for path, number, rule_id, message, text in findings:
    where = f"{path}:{number}" if number else path
    print(f"{where}: {rule_id} {message}" + (f": {text}" if text else ""))
counts = {}
for finding in findings:
    counts[finding[2]] = counts.get(finding[2], 0) + 1
def order(rule_id):
    prefix, numbers = rule_id.split("-")
    return (prefix != "DS", [int(n) for n in numbers.split(".")])
print()
for rule_id in sorted(counts, key=order):
    print(f"{rule_id:>9} {counts[rule_id]:5}")
print(f"{len(findings)} finding{'' if len(findings) == 1 else 's'}")
raise SystemExit(1 if findings else 0)
PY
