pub mod backup;
pub mod core_state;
pub mod filters;
pub mod fs_atomic;
pub mod health;
pub mod links;
pub mod merge;
pub mod ops;
pub mod paths;
pub mod recovery;
pub mod scan;
pub mod store;
pub mod watch;

pub use core_state::{app_data_dir, cache_dir, set_config};
pub use health::check_vault_health;
pub use ops::*;
pub use scan::scan_tree;
pub use store::{get_vault, open_vault, registry, vault_id_for, Vault};
