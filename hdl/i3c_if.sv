// SPDX-License-Identifier: Apache-2.0
`include "i3c_topology.svh"
interface i3c_if(input logic clk, rst_n);
  timeunit 1ns; timeprecision 1ps;
  import i3c_topology_pkg::*;
  // Only the active agent calls idle and transfer. Wire inputs to external pins.
  logic scl;
  logic sda_out;
  logic sda_oe;
  wire sda_in;
  modport peer(input scl, sda_out, sda_oe, output sda_in);
  task automatic tick(); @(negedge clk); endtask
  task automatic sample_edge(); @(posedge clk); endtask
  task automatic sdr(input bit v,pp);
    sda_out=v; sda_oe=pp || !v; tick(); scl=1; tick(); scl=0;
  endtask
  task automatic idle();
    scl='0; sda_out='0; sda_oe='0; scl=1;
  endtask
  task automatic transfer(
    input bit [6:0] addr,
    input bit [7:0] data,
    output logic [31:0] result);
    logic ack;
    result='0;
    if(sda_in!==1) $fatal(1,"I3C busy");
    sda_out=0; sda_oe=1; tick(); scl=0;
    for(int i=6;i>=0;i--) sdr(addr[i],0);
    sdr(0,0); sda_oe=0; tick(); scl=1; tick(); ack=sda_in; scl=0;
    if(ack===0) begin
      for(int i=7;i>=0;i--) sdr(data[i],1);
      sdr(~^data,1);
    end else $error("I3C NACK");
    sda_out=0; sda_oe=1; tick(); scl=1; tick(); sda_oe=0; tick();
  endtask
  clocking mon @(posedge clk);
    default input #1step;
    input rst_n, scl, sda_out, sda_oe, sda_in;
  endclocking
  i3c_checker u_checker (.*);
  `include "i3c_block.svh"
endinterface
