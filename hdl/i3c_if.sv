// SPDX-License-Identifier: Apache-2.0
`include "i3c_topology.svh"
`include "i3c_hdr_bt.svh"
interface i3c_if(input logic clk, rst_n);
  timeunit 1ns; timeprecision 1ps;
  import i3c_topology_pkg::*;
  import i3c_hdr_bt_pkg::*;
  wire [3:1] hdr_bt_sda_in;
  logic [3:1] hdr_bt_sda_out,hdr_bt_sda_oe=0;
  // Only the active agent calls idle and transfer. Wire inputs to external pins.
  logic scl;
  logic sda_out;
  logic sda_oe;
  wire sda_in;
  // Optional Target read-data value and valid driver indication.
  wire target_sda_observe_out,target_sda_observe_oe;
  // The resolved SCL input is used only by the shared-controller profile.
  wire scl_bus_in;
  wire [63:0] local_role_offer;
  bit shared_handoff,reset_controller_role;
  bit controller_role_active,scl_drive_enabled,od_pullup_enabled;
  bit handoff_probe,role_transition;
  bit dbr_suspended,dbr_activity_seen;
  bit pass_back_armed,borrowed_role_work_active;
  bit borrowed_role_done;
  topology updated_return_topology;
  bit hdr_bt_resolved_clock,hdr_bt_clock_released;
  time hdr_bt_clock_timeout=200ns;
  wire observed_scl=(shared_handoff || hdr_bt_resolved_clock)?scl_bus_in:scl;
  wire scl_pin_oe=(!shared_handoff || scl_drive_enabled) && !hdr_bt_clock_released;
  wire shared_sda_oe=sda_oe && (scl_drive_enabled || handoff_probe);
  always @(observed_scl or sda_in)
    if(dbr_suspended && (observed_scl!==1'b1 || sda_in!==1'b1)) dbr_activity_seen=1;

  task automatic reset_handoff_role();
    idle();
    role_transition=0; handoff_probe=0;
    dbr_suspended=0; dbr_activity_seen=0;
    pass_back_armed=0; borrowed_role_work_active=0;
    borrowed_role_done=0; updated_return_topology=null;
    controller_role_active=reset_controller_role;
    scl_drive_enabled=reset_controller_role;
    od_pullup_enabled=reset_controller_role;
  endtask

  task automatic configure_shared_controller(input bit initially_active);
    shared_handoff=1;
    reset_controller_role=initially_active;
    reset_handoff_role();
  endtask

  always @(negedge rst_n) if(shared_handoff) reset_handoff_role();
  modport peer(input scl, sda_out, sda_oe, output sda_in);
  task automatic tick(); @(negedge clk); endtask
  task automatic sample_edge(); @(posedge clk); endtask
  bit ce1_monitor_enable=0;
  localparam int unsigned SDR_CE1_STATUS=12;
  longint unsigned ce1_errors=0;
  always @(negedge rst_n) ce1_errors=0;

  function automatic bit sdr_ce1_mismatch(input bit intended);
    if(!ce1_monitor_enable || sda_in===intended) return 0;
    ce1_errors++;
    return 1;
  endfunction

  task automatic drive_sdr_bit(input bit value,push_pull,monitor_tx,output bit mismatch);
    sda_out=value;
    sda_oe=push_pull || !value;
    tick(); scl=1; tick();
    mismatch=monitor_tx && sdr_ce1_mismatch(value);
    scl=0;
  endtask

  task automatic sdr(input bit v,pp);
    bit unused;
    drive_sdr_bit(v,pp,0,unused);
  endtask

  task automatic sdr_checked_byte(input logic [7:0] value,input bit push_pull,with_parity,
      output bit mismatch);
    mismatch=0;
    for(int bit_index=7;bit_index>=0;bit_index--) begin
      drive_sdr_bit(value[bit_index],push_pull,1,mismatch);
      if(mismatch) return;
    end
    if(with_parity) drive_sdr_bit(~^value,push_pull,1,mismatch);
  endtask
  task automatic idle();
    scl='0; sda_out='0; sda_oe='0; hdr_bt_sda_oe='0; scl=1; hdr_bt_clock_released=0;
  endtask
  task automatic transfer(
    input bit [6:0] addr,
    input bit [7:0] data,
    output logic [31:0] result);
    logic ack;
    result='0;
    if(sda_in!==1) $fatal(1,"I3C busy");
    if(ce1_monitor_enable) begin
      logic [31:0] words[$],responses[$];
      int unsigned status;
      words.push_back({24'b0,data});
      transfer_block(int'(addr),0,0,words,{},responses,status);
      if(status) $error("I3C write failed with status %0d",status);
      return;
    end
    sda_out=0; sda_oe=1; tick(); scl=0;
    for(int i=6;i>=0;i--) sdr(addr[i],0);
    sdr(0,0);
    sample_sdr_header_ack(ack);
    if(addr==7'h7e && ack!==0) begin
      finish_broadcast_nack(ack);
      $error("I3C NACK");
      return;
    end
    if(ack===0) begin
      for(int i=7;i>=0;i--) sdr(data[i],1);
      sdr(~^data,1);
    end else $error("I3C NACK");
    sda_out=0; sda_oe=1; tick(); scl=1; tick(); sda_oe=0; tick();
  endtask
  clocking mon @(posedge clk);
    default input #1step;
    input rst_n, scl, observed_scl, sda_out, sda_oe, sda_in;
    input target_sda_observe_out,target_sda_observe_oe;
  endclocking
  i3c_checker u_checker(.clk(clk),.rst_n(rst_n),.scl(observed_scl),
    .sda_out(sda_out),.sda_oe(shared_handoff?shared_sda_oe:sda_oe),.sda_in(sda_in));
  `include "i3c_block.svh"
  `include "i3c_hdr_ddr_controller.svh"
  `include "i3c_handoff.svh"
  `include "i3c_mlane.svh"
  `include "i3c_hdr_bt_controller.svh"
endinterface
