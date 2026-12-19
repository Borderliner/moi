// Exercise the grammars directly, without theme overrides or a language server.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const onig = require("vscode-oniguruma");
const tm = require("vscode-textmate");
const ts = require("web-tree-sitter");

const editor = (...parts) => path.join(__dirname, "..", ...parts);
const source = (...parts) => fs.readFileSync(editor(...parts), "utf8");

async function scheme() {
    const file = process.argv[2] || editor("zed", "grammars", "scheme.wasm");
    const bytes = fs.readFileSync(file);
    // Zed links the WASI parser with an unused libc dependency. Emscripten
    // would fetch libc.so. Clear the dependency count in the test copy only.
    const mod = new WebAssembly.Module(bytes);
    const [section] = WebAssembly.Module.customSections(mod, "dylink.0");
    if (section) {
        const data = Buffer.from(section);
        const needed = data.indexOf(Buffer.from("\x02\x09\x01\x07libc.so"));
        if (needed !== -1) {
            assert.ok(WebAssembly.Module.imports(mod).every(i => i.kind !== "function"));
            bytes[bytes.indexOf(data) + needed + 2] = 0;
        }
    }
    return ts.Language.load(bytes);
}

async function run() {
    await onig.loadWASM(fs.readFileSync(require.resolve("vscode-oniguruma/release/onig.wasm")));
    const registry = new tm.Registry({
        onigLib: Promise.resolve(onig),
        loadGrammar: async () => JSON.parse(source("vscode", "moi.tmLanguage.json"))
    });
    const grammar = await registry.loadGrammar("source.moi");
    await ts.Parser.init();
    const lang = await scheme();
    const parser = new ts.Parser();
    parser.setLanguage(lang);
    const query = file => new ts.Query(lang, source("zed", "languages", "moi", file));
    const highlights = query("highlights.scm");
    query("brackets.scm");
    query("indents.scm");
    const outline = query("outline.scm");

    function check(text, expected, name) {
        let stack = tm.INITIAL;
        const tokens = [];
        for (const line of text.split("\n")) {
            const result = grammar.tokenizeLine(line, stack);
            stack = result.ruleStack;
            for (const token of result.tokens) {
                tokens.push([line.slice(token.startIndex, token.endIndex), token.scopes.at(-1)]);
            }
        }
        const tree = parser.parse(text);
        const captures = highlights.captures(tree.rootNode);
        for (const [word, scope, capture] of expected) {
            const actual = tokens.find(([s]) => s === word);
            assert.equal(actual?.[1], scope + ".moi", "VS Code " + word + " in " + text);
            const roles = captures.filter(c => c.node.text === word && !c.name.startsWith("_"))
                                  .map(c => c.name);
            assert.equal(roles.at(-1), capture, "Zed " + word + " in " + text);
            if (capture === "variable") assert.ok(!roles.includes("function"), word);
        }
        if (name) {
            const names = outline.captures(tree.rootNode).filter(c => c.name === "name");
            assert.deepEqual(names.map(c => c.node.text), [name]);
        }
        tree.delete();
    }

    const args = ["count", "event"].map(s => [s, "variable.parameter", "variable"]);
    for (const form of ["defevent", "defview", "defmemo", "defn"]) {
        const roles = [[form, "keyword.declaration", "keyword"],
                       ["update", "entity.name.function", "function"], ...args];
        check("(" + form + " update [count event]\n  ...)", roles, "update");
        check("(" + form + " ; heading\n update \"doc\" [count\n event]\n (send next))",
              [...roles, ["send", "entity.name.function.call", "function"],
               ["next", "variable.other.readwrite", "variable"]], "update");
    }
    for (const form of ["defsignal", "defcomputed"]) {
        check("(" + form + " clicks 0)", [[form, "keyword.declaration", "keyword"],
              ["clicks", "variable.other.constant", "variable"]], "clicks");
    }
    check("(defcomputed doubled (* 2 @clicks))", [["@clicks", "variable.other.readwrite", "variable"]], "doubled");
    check("(fn [count event] (list count event))", args);
    // Local aliases stay ordinary calls in both grammars. The SDK supplies
    // their custom rules only when it resolves the imported package.
    check("(v/validate-fields [name title (v/required message)])",
          [["v/validate-fields", "entity.name.function.call", "function"],
           ["v/required", "entity.name.function.call", "function"]]);
    check("(defn read [{Task [title as label]} count] label)",
          [["label", "variable.parameter", "variable"], args[0]], "read");
    check('(ui/row (ui/spacer) (ui/text "A") (ui/text "B") (ui/spacer))',
          ["ui/row", "ui/spacer", "ui/text"].map(s => [s, "entity.name.function.call", "function"]));
    check("(defstruct State [count 0])", [["State", "entity.name.type", "type"]], "State");
    check("(defstruct Point x y)", [["Point", "entity.name.type", "type"]], "Point");
    check("(defn render [{Task id [owner as {User name}]}] name)",
          [["Task", "entity.name.type", "type"], ["id", "variable.parameter", "variable"],
           ["User", "entity.name.type", "type"], ["name", "variable.parameter", "variable"]], "render");
    check("(match task [{Task title} => title] [else => #f])",
          [["match", "keyword.control", "keyword"], ["Task", "entity.name.type", "type"]]);
    const marker = ["=>", "keyword.operator", "operator"];
    check('(test "totals" (expect (+ 1 2) => 3))',
          [["test", "keyword.control", "keyword"], ["expect", "keyword.control", "keyword"], marker]);
    check('(test-each "scale" [n] [[2]] (expect-near (* n .5) => 1 .01))',
          [["test-each", "keyword.control", "keyword"], ["expect-near", "keyword.control", "keyword"], marker]);
    check('(with-fixture [p (open) (close p)] (expect-raises error? (fail)))',
          [["with-fixture", "keyword.control", "keyword"], ["expect-raises", "keyword.control", "keyword"]]);
    const guard = ["when", "keyword.control", "keyword"];
    const fallback = ["else", "keyword.control", "keyword"];
    check("(defevent update [count event]\n  (on (add n)\n    when (positive? n)\n    => (+ count n))\n  (else => count))",
          [...args, ["on", "keyword.control", "keyword"], ["add", "constant.other.event", "constant"],
           ["n", "variable.other.readwrite", "variable"], guard, marker, fallback], "update");
    check("(match reply [(:ok n) when n => n] [else => 0])",
          [[":ok", "constant.language", "constant"], guard, marker, fallback]);
    check("(defn named [on when] (list on when))",
          [["on", "variable.parameter", "variable"], ["when", "variable.parameter", "variable"]]);
    check("(defevent route [s e] (on (set {Task title}) => (when title (show title)) s) (else => s))\n(defn after [x] x)",
          [["Task", "entity.name.type", "type"], ["show", "entity.name.function.call", "function"],
           ["after", "entity.name.function", "function"]]);
    check("(let ([count 1]) (display count))", [["count", "variable.other.readwrite", "variable"]]);
    check("(import (open app/model))", [["open", "keyword.control", "keyword"]]);
    console.log("PASS VS Code TextMate and Zed Tree-sitter declarations, parameters and calls");
}

run().catch(error => { console.error(error); process.exitCode = 1; });
