class i3c_cfg extends uvm_object;
  `uvm_object_utils(i3c_cfg)
  virtual i3c_if vif;
  uvm_active_passive_enum mode=UVM_PASSIVE;
  bit check_sdr_parity=0,track_addresses=0;
  int unsigned max_cycles=200000;
  int unsigned drain_time_ns=0,decode_limit=200000;
  bit trace_en=0,en_monitor_ap=1,en_cov=1;
  virtual function void validate();
    if(vif==null || !max_cycles || !(mode inside {UVM_ACTIVE,UVM_PASSIVE}))
      `uvm_fatal("I3C_VIP_CFG","Invalid interface, mode, watchdog or decoder format")
  endfunction
  function new(string name="i3c_cfg"); super.new(name); endfunction
endclass
