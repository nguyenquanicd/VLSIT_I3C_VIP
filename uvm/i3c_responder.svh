// SPDX-License-Identifier: Apache-2.0
class i3c_responder extends uvm_component;
  `uvm_component_utils(i3c_responder)
  virtual i3c_responder_if vif;
  uvm_analysis_port #(i3c_responder_pkg::packet) observed;
  function new(string name,uvm_component parent);
    super.new(name,parent);
    observed=new("observed",this);
  endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if(!uvm_config_db #(virtual i3c_responder_if)::get(this,"","vif",vif))
      `uvm_fatal("VIF","Missing i3c_responder_if")
  endfunction
  task post(i3c_responder_pkg::packet response);
    i3c_responder_pkg::packet snapshot;
    if(response==null) `uvm_fatal("REPLY","Null policy packet")
    snapshot=new response;
    vif.replies.put(snapshot);
  endtask
  function void post_key(input bit [63:0] k,input i3c_responder_pkg::packet response);
    vif.post_key(k,response);
  endfunction
  function bit queue_event(input bit hot,input byte unsigned payload[$],
                           input int unsigned retries=0);
    return vif.queue_event(hot,payload,retries);
  endfunction
  task run_phase(uvm_phase phase);
    i3c_responder_pkg::packet p;
    fork
      vif.serve();
      forever begin
        vif.requests.get(p);
        observed.write(p);
      end
    join
  endtask
endclass
