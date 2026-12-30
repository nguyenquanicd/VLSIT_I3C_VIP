// SPDX-License-Identifier: Apache-2.0
class i3c_block_seq extends uvm_sequence #(i3c_item);
  `uvm_object_utils(i3c_block_seq)
  i3c_cfg cfg;
  i3c_item last_item;
  rand int unsigned count;
  rand bit [31:0] payload[];
  constraint shape { payload.size()==count; }
  bit prepared;

  rand bit [6:0] address;
  rand bit rd,broadcast;
  constraint legal {
    count inside {[1:64]}; !(broadcast && rd); address inside {[8:119]};
    !(address inside {62,94,110,118});
    broadcast -> (count==1 && payload[0] inside {0,1,6,7});
  }

  function new(string name="i3c_block_seq");
    super.new(name);
  endfunction
  function void post_randomize();
    prepared=1;
  endfunction
  virtual function void configure_item(i3c_item q);
    q.opt_addr=address; q.opt_read_en=rd; q.opt_broadcast=broadcast;
  endfunction
  virtual task body();
    i3c_item q;
    if(!uvm_config_db #(i3c_cfg)::get(get_sequencer(),"","cfg",cfg))
      `uvm_fatal("I3C_SEQ","Missing sequencer configuration")
    if(!prepared) begin
      if(!this.randomize()) `uvm_fatal("I3C_SEQ","Inconsistent constraints")
    end
    prepared=0;
    q=i3c_item::type_id::create("block");
    start_item(q);
    q.extended_mode=1;
    foreach(payload[k]) q.words.push_back(payload[k] & 32'hff);
    configure_item(q);
    finish_item(q);
    last_item=q;
  endtask
endclass

class i3c_private_read_seq extends i3c_block_seq;
  `uvm_object_utils(i3c_private_read_seq)
  constraint variant { rd==1; }
  function new(string name="i3c_private_read_seq");
    super.new(name);
  endfunction
endclass

class i3c_private_write_seq extends i3c_block_seq;
  `uvm_object_utils(i3c_private_write_seq)
  constraint variant { rd==0; broadcast==0; }
  function new(string name="i3c_private_write_seq");
    super.new(name);
  endfunction
endclass

class i3c_rstdaa_seq extends i3c_block_seq;
  `uvm_object_utils(i3c_rstdaa_seq)
  constraint variant { broadcast==1; payload[0]==6; }
  function new(string name="i3c_rstdaa_seq");
    super.new(name);
  endfunction
endclass

class i3c_error_seq extends uvm_sequence #(i3c_item);
  `uvm_object_utils(i3c_error_seq)
  i3c_item last_item;
  function new(string name="i3c_error_seq");
    super.new(name);
  endfunction
  virtual task body();
    last_item=i3c_item::type_id::create("fault");
    start_item(last_item);
    last_item.inj=i3c_item::UNKNOWN_DATA;
    last_item.exp_chk_id=i3c_chk_pkg::CHECK_ID;
    finish_item(last_item);
  endtask
endclass
