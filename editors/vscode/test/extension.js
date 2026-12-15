// Run with VS Code's extension test host, using a fresh user-data directory.
const assert = require("node:assert/strict");
const path = require("node:path");
const vscode = require("vscode");

exports.run = async function () {
    const file = path.resolve(__dirname, "../../../examples/tasks/main.moi");
    const doc = await vscode.workspace.openTextDocument(file);
    await vscode.window.showTextDocument(doc);
    assert.equal(doc.languageId, "moi");
    const ext = vscode.extensions.getExtension("Borderliner.moi-language");
    await ext.activate();
    const run = vscode.commands.executeCommand;
    const at = (d, s, n) => d.positionAt(d.getText().indexOf(s) + n);
    const defs = await run("vscode.executeDefinitionProvider", doc.uri, at(doc, "container/run", 11));
    const scheme = defs.find(d => d.uri.fsPath.endsWith("container.sls"));
    assert.ok(scheme, "jump to Scheme re-export");
    const lib = await vscode.workspace.openTextDocument(scheme.uri);
    await vscode.window.showTextDocument(lib);
    const refs = await run("vscode.executeReferenceProvider", lib.uri, scheme.range.start);
    assert.ok(refs.some(r => r.uri.fsPath === doc.uri.fsPath), "find the importing app from the library");
    await vscode.window.showTextDocument(doc);
    const list = await run("vscode.executeCompletionItemProvider", doc.uri, at(doc, "task.id", 5));
    assert.ok(list.items.some(x => x.label === "completed?"), "Task fields");
    const hints = await run("vscode.executeSignatureHelpProvider", doc.uri, at(doc, "container/run initial", 14));
    assert.ok(hints.signatures[0].label.includes("initial update view"), "signature");
    const hover = async (s, n) => {
        const info = await run("vscode.executeHoverProvider", doc.uri, at(doc, s, n));
        return info.flatMap(h => h.contents).map(c => c.value || c).join("\n");
    };
    const contents = await hover("ui/text", 5);
    assert.match(contents, /ui\/text string[\s\S]*Returns[\s\S]*Example[\s\S]*ui\/text "Today"/);
    assert.doesNotMatch(contents, /expansion|define-syntax|gensym/i);
    assert.match(await hover("font-size", 3), /font-size :title/);
    assert.match(await hover("container/run", 11), /container\/run initial update view[\s\S]*Example/);
    assert.match(await hover("list", 2), /list value[\s\S]*proper list[\s\S]*Example/);
    assert.match(await hover("import", 3), /import import-set[\s\S]*prelude/);
    assert.match(await hover("prefix", 3), /prefix import-set prefix[\s\S]*ui\/text/);
    const pos = at(doc, "ui/text", 5);
    vscode.window.activeTextEditor.selection = new vscode.Selection(pos, pos);
    await run("moi.expand");
    const expanded = vscode.window.activeTextEditor.document;
    assert.notEqual(expanded.uri.toString(), doc.uri.toString());
    assert.match(expanded.getText(), /label/);
    if (process.env.MOI_EDITOR_REPORT) {
        require("node:fs").writeFileSync(process.env.MOI_EDITOR_REPORT, "PASS");
    }
    console.log("PASS VS Code moi activation, Scheme round trip, completion, hover and signatures");
};
