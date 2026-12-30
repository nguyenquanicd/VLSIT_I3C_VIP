class i3c_cfg extends uvm_object;
  `uvm_object_utils(i3c_cfg)
  virtual i3c_if vif;
  uvm_active_passive_enum mode=UVM_PASSIVE;
  int unsigned max_cycles=200000;
  function new(string name="i3c_cfg"); super.new(name); endfunction
endclass
