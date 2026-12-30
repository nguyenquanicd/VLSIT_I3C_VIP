class i3c_monitor extends uvm_monitor;
  `uvm_component_utils(i3c_monitor)
  i3c_cfg cfg;
  uvm_analysis_port #(i3c_sample) samples;
  function new(string name,uvm_component parent);
    super.new(name,parent); samples=new("samples",this);
  endfunction
  task run_phase(uvm_phase phase);
    i3c_sample pkt;
    forever begin
      @(cfg.vif.mon);
      if(cfg.vif.mon.rst_n!==1) continue;
      pkt=i3c_sample::type_id::create("pkt");
      pkt.stamp=$time;
      pkt.scl=cfg.vif.mon.scl;
      pkt.sda_out=cfg.vif.mon.sda_out;
      pkt.sda_oe=cfg.vif.mon.sda_oe;
      pkt.sda_in=cfg.vif.mon.sda_in;
      samples.write(pkt);
    end
  endtask
endclass
