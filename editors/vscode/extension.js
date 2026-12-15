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
    const env = { ...process.env };
    if (!configured && local.sdk) env.MOI_SDK = local.sdk;
    if (process.platform === "win32") {
        if (cli && /\.ps1$/i.test(cli)) {
            return { command: "powershell.exe", args: ["-NoProfile", "-File", cli, "lsp"], options: { env } };
        }
        if (!cli || /\.cmd$/i.test(cli)) {
            // Search absolute PATH directories only. cmd normally searches
            // the workspace first, which would let a project shadow the SDK.
            const dirs = (process.env.PATH || "").split(path.delimiter).map(d => d.replace(/^"|"$/g, ""));
            env.MOI_LAUNCHER = cli || dirs.filter(d => path.isAbsolute(d))
                .map(d => path.join(d, "moi.cmd")).find(p => fs.existsSync(p));
            if (!env.MOI_LAUNCHER) throw new Error("Install the moi SDK on PATH");
            return {
                command: path.join(process.env.SystemRoot, "System32", "cmd.exe"),
                args: ["/d", "/v:off", "/s", "/c", '""%MOI_LAUNCHER%" lsp"'],
                options: { env, windowsVerbatimArguments: true }
            };
        }
    }
    return { command: cli || "moi", args: ["lsp"], options: { env } };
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
