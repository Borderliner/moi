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
        let cli = if let Some(path) = custom.path {
            path
        } else if let Some(path) = option_env!("MOI_EDITOR_CLI") {
            if let Some(sdk) = option_env!("MOI_EDITOR_SDK") {
                env.push(("MOI_SDK".into(), sdk.into()));
            }
            path.into()
        } else {
            tree.which(if windows { "moi.cmd" } else { "moi" })
                .ok_or("Install the moi SDK on PATH")?
        };
        let (command, args) = if windows && cli.to_ascii_lowercase().ends_with(".cmd") {
            env.push(("MOI_LAUNCHER".into(), format!("\"{cli}\"")));
            (
                tree.which("cmd.exe").ok_or("Cannot find cmd.exe")?,
                ["/d", "/v:off", "/c", "%MOI_LAUNCHER%", "lsp"]
                    .into_iter()
                    .map(String::from)
                    .collect(),
            )
        } else if windows && cli.to_ascii_lowercase().ends_with(".ps1") {
            (
                tree.which("powershell.exe").ok_or("Use moi.cmd")?,
                vec!["-NoProfile".into(), "-File".into(), cli, "lsp".into()],
            )
        } else {
            (cli, vec!["lsp".into()])
        };
        Ok(zed::Command {
            command,
            args: custom.arguments.unwrap_or(args),
            env,
        })
    }
}

zed::register_extension!(Moi);
