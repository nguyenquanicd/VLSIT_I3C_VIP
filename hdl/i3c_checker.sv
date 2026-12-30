interface i3c_checker(
  input logic clk,
  input logic rst_n,
  input logic scl,
  input logic sda_out,
  input logic sda_oe,
  input logic sda_in
);
  timeunit 1ns; timeprecision 1ps;
  a_i3c_001: assert property (@(posedge clk) disable iff (rst_n!==1'b1)
    sda_oe |-> !$isunknown(sda_out)) else $error(i3c_chk_pkg::CHECK_ID);
  c_i3c_activity: cover property (@(posedge clk) disable iff (rst_n!==1'b1)
    $rose(scl) || (scl && $changed(sda_in)));
  c_i3c_fault_condition: cover property (@(posedge clk) disable iff (rst_n!==1'b1)
     (sda_oe));
 endinterface
