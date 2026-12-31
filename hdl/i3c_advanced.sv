// SPDX-License-Identifier: Apache-2.0
`include "i3c_hdr_bt.svh"

// Lane-level transport for preframed streams. Lane zero carries SDA.
interface i3c_lanes_if #(parameter int LANES=2)(input logic ref_clk,
  input logic [LANES-1:0] sampled);
  timeunit 1ns; timeprecision 1ps;
  import i3c_hdr_bt_pkg::*;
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
  task automatic exchange_hdr_bt(const ref bt_edges_t edges,
      output bt_samples_t observed,output bt_status_t status);
    bit [LANES-1:0] symbols[$],owners[$];
    logic [LANES-1:0] samples[$];
    observed.delete();
    status=BT_BAD_ARGUMENT;
    if(scl!==0 || edges.size()%2) return;
    foreach(edges[i]) begin
      if((edges[i].drive >> LANES)!=0 || $isunknown(edges[i].value & edges[i].drive)) return;
      symbols.push_back(edges[i].value[LANES-1:0]);
      owners.push_back(edges[i].drive[LANES-1:0]);
    end
    exchange(symbols,owners,samples);
    foreach(samples[i]) begin
      logic [3:0] row;
      row='z;
      row[LANES-1:0]=samples[i];
      observed.push_back(row);
    end
    status=BT_OK;
  endtask

task automatic mapped_exchange(input bit serial_bits[$],input int unsigned drive_count,
      input int unsigned lane_map[LANES],output logic result[$]);
    bit [LANES-1:0] symbols[$],owners[$],used;
    logic [LANES-1:0] samples[$];
    if(serial_bits.size()%LANES || drive_count>serial_bits.size()) $fatal(1,"Invalid symbol length");
    foreach(lane_map[i]) begin
      if(lane_map[i]>=LANES || used[lane_map[i]]) $fatal(1,"Invalid lane map");
      used[lane_map[i]]=1;
    end
    foreach(serial_bits[i]) begin
      if(i%LANES==0) begin symbols.push_back(0); owners.push_back(0); end
      symbols[i/LANES][lane_map[i%LANES]]=serial_bits[i];
      owners[i/LANES][lane_map[i%LANES]]=i<drive_count;
    end
    exchange(symbols,owners,samples);
    result.delete();
    foreach(serial_bits[i]) result.push_back(samples[i/LANES][lane_map[i%LANES]]);
  endtask
endinterface
