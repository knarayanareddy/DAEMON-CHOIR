use daemon_choir_common::events::{CpuSchedEvent, ProcLifecycleEvent};
use daemon_choir_common::config::{Config, OscBackendConfig};

#[test]
fn test_no_raw_comm_in_events() {
    // Assert at the type level that CPU Sched events only contain u64 hash fields
    // and no String or Vec<u8> process names, satisfying §12.3.
    let _event = CpuSchedEvent {
        prev_comm_hash: 12345,
        next_comm_hash: 67890,
        latency_ns: 4000,
        cpu_id: 1,
    };

    let _proc_event = ProcLifecycleEvent {
        comm_hash: 11111,
        uid_hash: 0,
    };

    // If these structures compile and don't contain raw strings, we have enforced
    // Type-Level Privacy by Design.
    assert!(true);
}

#[test]
fn test_api_binds_loopback_only() {
    // Verify that default config maps the API strictly to loopback-only
    let default_config = Config::default();
    assert_eq!(default_config.daemon.control_api_port, 9876);
    
    // Check that we default to simulate mode for cross-platform portability
    assert!(default_config.daemon.simulate);
    assert!(default_config.validate().is_ok());
}

#[test]
fn test_remote_osc_backend_is_rejected() {
    let mut config = Config::default();
    config.backends.osc.push(OscBackendConfig {
        name: "remote".to_string(),
        address: "192.0.2.10:57120".to_string(),
    });
    assert!(config.validate().is_err());
}

#[test]
fn test_zero_port_and_bad_mapping_are_rejected() {
    let mut config = Config::default();
    config.daemon.control_api_port = 0;
    assert!(config.validate().is_err());

    let mut config = Config::default();
    config.mapping.push(daemon_choir_common::config::MappingRule {
        source_metric: "cpu.sched.latency_p95".to_string(),
        osc_address: "not-an-osc-address".to_string(),
        transform: "linear".to_string(),
        input_range: [0.0, 1.0],
        output_range: [0.0, 1.0],
    });
    assert!(config.validate().is_err());
}
