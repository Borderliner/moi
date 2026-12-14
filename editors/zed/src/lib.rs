use zed_extension_api::{self as zed, settings::LspSettings};

struct Moi;

impl zed::Extension for Moi {
    fn new() -> Self {
        Self
    }

    fn language_server_command(
        &mut self,
        id: &zed::LanguageServerId,
        tree: &zed::Worktree,
    ) -> zed::Result<zed::Command> {
        let custom = LspSettings::for_worktree(id.as_ref(), tree)?
            .binary
            .unwrap_or(zed::settings::CommandSettings {
                path: None,
                arguments: None,
                env: None,
            });
        let mut env: zed::EnvVars = custom.env.unwrap_or_default().into_iter().collect();
        let windows = zed::current_platform().0 == zed::Os::Windows;
        let (command, args) = if let Some(path) = custom.path {
            (path, vec!["lsp".into()])
        } else if let Some(cli) = option_env!("MOI_EDITOR_CLI") {
            // Developer builds can follow an SDK checkout without modifying PATH.
            if let Some(sdk) = option_env!("MOI_EDITOR_SDK") {
                env.push(("MOI_SDK".into(), sdk.into()));
            }
            (
                tree.which("pwsh").ok_or("Install PowerShell 7 on PATH")?,
                vec![
                    "-NoProfile".into(),
                    "-File".into(),
                    cli.into(),
                    "lsp".into(),
                ],
            )
        } else if windows {
            (
                tree.which("pwsh").ok_or("Install PowerShell 7 on PATH")?,
                vec![
                    "-NoProfile".into(),
                    "-Command".into(),
                    "& (Get-Command moi.cmd -CommandType Application -ErrorAction Stop).Source lsp"
                        .into(),
                ],
            )
        } else {
            (
                tree.which("moi").ok_or("Install the moi SDK on PATH")?,
                vec!["lsp".into()],
            )
        };
        Ok(zed::Command {
            command,
            args: custom.arguments.unwrap_or(args),
            env,
        })
    }
}

zed::register_extension!(Moi);
