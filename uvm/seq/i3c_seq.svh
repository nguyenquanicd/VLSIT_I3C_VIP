class i3c_seq extends uvm_sequence #(i3c_item);
  `uvm_object_utils(i3c_seq)
  i3c_item transaction;
  function new(string name="i3c_seq"); super.new(name); endfunction
  task body();
    if(transaction==null) transaction=i3c_item::type_id::create("transaction");
    start_item(transaction); finish_item(transaction);
  endtask
endclass
