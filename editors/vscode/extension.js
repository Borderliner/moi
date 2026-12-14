const vscode = require("vscode");
const { LanguageClient } = require("vscode-languageclient/node");
const fs = require("node:fs");
const path = require("node:path");

let client;

function serverOptions(context) {
    // An optional local build can target a checkout without changing the
    // machine's default moi installation. Never resolve a workspace script.
    const localPath = context.asAbsolutePath("local.json");
    const local = fs.existsSync(localPath) ? JSON.parse(fs.readFileSync(localPath, "utf8")) : {};
    const configured = vscode.workspace.getConfiguration("moi.server").get("path");
    const cli = configured || local.cli;
    if (cli && !path.isAbsolute(cli)) throw new Error("moi.server.path must be absolute");
    if (cli && /\.ps1$/i.test(cli)) {
        const env = { ...process.env };
        if (!configured && local.sdk) env.MOI_SDK = local.sdk;
        return { command: "pwsh", args: ["-NoProfile", "-File", cli, "lsp"], options: { env } };
    }
    if (process.platform === "win32" && (!cli || /\.cmd$/i.test(cli))) {
        const env = { ...process.env, MOI_LAUNCHER: cli || "moi.cmd" };
        return {
            command: "pwsh",
            args: ["-NoProfile", "-Command", "& (Get-Command $env:MOI_LAUNCHER -CommandType Application -ErrorAction Stop).Source lsp"],
            options: { env }
        };
    }
    return { command: cli || "moi", args: ["lsp"] };
}

async function activate(context) {
    client = new LanguageClient("moi", "moi", serverOptions(context), {
        documentSelector: [
            { scheme: "file", language: "moi" },
            { scheme: "file", pattern: "**/*.sls" }
        ],
        synchronize: {
            fileEvents: vscode.workspace.createFileSystemWatcher("**/*.{moi,sls}")
        }
    });
    context.subscriptions.push(client, vscode.commands.registerCommand("moi.expand", async () => {
        const editor = vscode.window.activeTextEditor;
        if (!editor || editor.document.languageId !== "moi") return;
        const text = await client.sendRequest("moi/expand", {
            textDocument: { uri: editor.document.uri.toString() },
            position: editor.selection.active
        });
        if (!text) {
            vscode.window.showInformationMessage("Place the cursor on a moi syntax or view macro.");
            return;
        }
        const doc = await vscode.workspace.openTextDocument({ language: "scheme", content: text });
        await vscode.window.showTextDocument(doc, vscode.ViewColumn.Beside);
    }));
    await client.start();
}

async function deactivate() {
    await client?.stop();
}
module.exports = { activate, deactivate };
