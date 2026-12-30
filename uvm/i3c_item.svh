class i3c_item extends uvm_sequence_item;
  `uvm_object_utils(i3c_item)
  rand bit [6:0] addr;
  rand bit [7:0] data;
  logic [31:0] result;
  bit aborted;
  function new(string name="i3c_item");
    super.new(name);
    addr=32; data=165;
  endfunction
endclass

class i3c_sample extends uvm_sequence_item;
  `uvm_object_utils(i3c_sample)
  logic scl;
  logic sda_out;
  logic sda_oe;
  logic sda_in;
  time stamp;
  function new(string name="i3c_sample"); super.new(name); endfunction
endclass
