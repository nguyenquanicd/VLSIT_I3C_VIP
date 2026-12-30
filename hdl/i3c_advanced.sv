// SPDX-License-Identifier: Apache-2.0

// Lane-level transport for preframed streams. Lane zero carries SDA.
interface i3c_lanes_if #(parameter int LANES=2)(input logic ref_clk,
  input logic [LANES-1:0] sampled);
  timeunit 1ns; timeprecision 1ps;
  logic [LANES-1:0] drive,enable;
  logic scl=0;
  initial if(!(LANES inside {1,2,4})) $fatal(1,"I3C lane count");
  task automatic exchange(input bit [LANES-1:0] symbols[$],ownership[$],
                          output logic [LANES-1:0] observed[$]);
    observed.delete();
    if(symbols.size()!=ownership.size()) $fatal(1,"Missing lane ownership");
    foreach(symbols[i]) begin
      drive=symbols[i]; enable=ownership[i];
      @(negedge ref_clk); scl=!scl; @(posedge ref_clk);
      observed.push_back(sampled);
    end
    enable=0;
  endtask
endinterface
