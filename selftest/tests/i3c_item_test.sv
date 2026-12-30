module i3c_item_test;
  timeunit 1ns; timeprecision 1ps;
  import i3c_vip_pkg::*;
  initial begin
    i3c_item item;
    item=new();
    if ({item.addr, item.data} !== 15'd8357)
      $fatal(1,"Default request changed");
  end
endmodule
