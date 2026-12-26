use anyhow::Result;

use crate::api::vault_api::{CoreConfig, CoreInfo};
use crate::vault::core_state;

#[flutter_rust_bridge::frb(init)]
pub fn init_app() {
    flutter_rust_bridge::setup_default_user_utils();
}

/// Initializes global app directories used by the native core.
///
/// Safe to call more than once; subsequent calls only update the directories.
pub async fn init_core(config: CoreConfig) -> Result<CoreInfo> {
    core_state::set_config(config)
}
