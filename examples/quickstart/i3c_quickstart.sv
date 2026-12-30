package i3c_quickstart_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import i3c_vip_pkg::*;
  `include "uvm_macros.svh"
  class i3c_quickstart extends uvm_env;
    `uvm_component_utils(i3c_quickstart)
    i3c_agent agent;
    function new(string name,uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
      i3c_cfg cfg;
      super.build_phase(phase);
      cfg=new();
      if(!uvm_config_db #(virtual i3c_if)::get(this,"","vif",cfg.vif))
        `uvm_fatal("VIF","Set vif at the environment instance")
      cfg.mode=UVM_ACTIVE;
      uvm_config_db #(i3c_cfg)::set(this,"agent","cfg",cfg);
      agent=i3c_agent::type_id::create("agent",this);
    endfunction
    task run_phase(uvm_phase phase);
    i3c_seq seq;
    phase.raise_objection(this);
    seq=i3c_seq::type_id::create("seq");
    seq.start(agent.sequencer);
    phase.drop_objection(this);
  endtask
  endclass
endpackage
