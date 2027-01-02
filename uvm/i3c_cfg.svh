class i3c_cfg extends uvm_object;
  `uvm_object_utils(i3c_cfg)
  virtual i3c_if vif;
  uvm_active_passive_enum mode=UVM_PASSIVE;
  bit check_sdr_parity=0,track_addresses=0;
  bit decode_hdr_bt=0;
  bit [7:0] hdr_bt_bus_format=0;
  int unsigned hdr_bt_max_edges=65536;
  time hdr_ddr_boundary_min_hold=0;
  bit observe_dead_bus=0;
  time dead_bus_threshold=50ms;
  bit observe_sdr_target_errors=0,sdr_idle_recovery_enable=0;
  bit observe_sdr_controller_errors=0;
  bit observe_sdr_target_contention=0;
  bit te2_preserve_direct_ccc=0;
  time sdr_hdr_exit_min_hold=0;
  int unsigned max_cycles=200000;
  int unsigned drain_time_ns=0,decode_limit=200000;
  bit trace_en=0,en_monitor_ap=1,en_cov=1;
  virtual function void validate();
    if(vif==null || !max_cycles || !(mode inside {UVM_ACTIVE,UVM_PASSIVE}))
      `uvm_fatal("I3C_VIP_CFG","Invalid interface, mode, watchdog or decoder format")
    if(decode_hdr_bt && (!i3c_topology_pkg::valid_hdr_bt_format(hdr_bt_bus_format) ||
       hdr_bt_max_edges<56))
      `uvm_fatal("I3C_VIP_CFG","Invalid HDR-BT capture coding or edge capacity")
    if(observe_dead_bus && !dead_bus_threshold)
      `uvm_fatal("I3C_VIP_CFG","Dead-bus observation requires a positive threshold")
  endfunction
  function new(string name="i3c_cfg"); super.new(name); endfunction
endclass
