// SPDX-License-Identifier: Apache-2.0
package i3c_responder_pkg;
  timeunit 1ns; timeprecision 1ps;
  class packet;
    bit [63:0] address;
    bit [31:0] id,meta,code;
    bit write;
    int unsigned delay_cycles,count;
    logic [31:0] data[$],mask[$],side[$];
    function logic [31:0] word(int unsigned i);
      return i<data.size()?data[i]:0;
    endfunction
    function logic [31:0] strobe(int unsigned i);
      return i<mask.size()?mask[i]:'1;
    endfunction
    function logic [31:0] aux(int unsigned i);
      return i<side.size()?side[i]:0;
    endfunction
  endclass
endpackage

interface i3c_responder_if  (
  input logic clk,rst_n,
  input logic scl,sda,output logic sda_out,sda_oe
);
  timeunit 1ns; timeprecision 1ps;
  import i3c_responder_pkg::*;
  mailbox #(packet) requests=new();
  mailbox #(packet) replies=new();
  bit blocking_reply=0;
  bit running=0;
  int unsigned reset_epoch=0;
  task automatic next_reply(output packet p);
    if(blocking_reply) replies.get(p);
    else if(!replies.try_get(p)) p=new();
  endtask

  bit [47:0] pid;
  bit [7:0] bcr,dcr,ccc;
  bit [6:0] dynamic_addr;
  bit assigned,daa,direct_pending;
  task automatic read_byte(output logic [7:0] v);
    for(int j=7;j>=0;j--) begin @(posedge scl); v[j]=sda; end
  endtask
  task automatic request_ibi(output bit accepted);
    bit [7:0] h;
    h={dynamic_addr,1'b1}; accepted=0;
    if(!assigned) return;
    wait(sda && scl); sda_out=0; sda_oe=1;
    for(int j=7;j>=0;j--) begin
      @(negedge scl); sda_oe=!h[j]; @(posedge scl);
      if(h[j] && !sda) begin sda_oe=0; return; end
    end
    @(negedge scl); sda_oe=0; @(posedge scl); accepted=!sda;
  endtask

  task automatic idle();
    sda_out=0; sda_oe=0; direct_pending=0;
  endtask

  task automatic respond();
    packet q,r;
    do @(negedge sda); while(scl!==1);
    forever begin
      logic [7:0] h,v;
      bit restart;
      q=new(); restart=0;
      read_byte(h); q.address=h[7:1]; q.write=!h[0];
      if(!(h[7:1]==7'h7e || (assigned && h[7:1]==dynamic_addr))) begin @(negedge scl); return; end
      @(negedge scl); sda_out=0; sda_oe=1; @(posedge scl); @(negedge scl); sda_oe=0;
      if(h==8'hfd && daa) begin
        bit [63:0] stream;
        stream={pid,bcr,dcr};
        for(int i=63;i>=0;i--) begin
          sda_oe=!stream[i]; @(posedge scl);
          if(stream[i] && !sda) begin sda_oe=0; return; end
          @(negedge scl);
        end
        sda_oe=0; read_byte(v); @(negedge scl);
        if(^v) begin
          dynamic_addr=v[7:1]; assigned=1; daa=0; sda_oe=1;
          @(posedge scl); @(negedge scl); sda_oe=0;
        end else q.code=2;
        q.data.push_back(v); requests.put(q); return;
      end
      if(direct_pending && h[7:1]!=7'h7e) begin q.meta=ccc; direct_pending=0; end
      fork
        begin
          if(h[0]) begin
            next_reply(r);
            foreach(r.data[i]) begin
              sda_oe=1;
              for(int j=7;j>=0;j--) begin sda_out=r.data[i][j]; @(posedge scl); @(negedge scl); end
              sda_out=0; sda_oe=(i==r.data.size()-1);
              @(posedge scl); @(negedge scl); sda_oe=0;
              if(!sda) break;
            end
          end else forever begin
            read_byte(v); @(posedge scl);
            if(sda!==~^v) q.code=2;
            q.data.push_back(v);
            if(h==8'hfc && q.data.size()==1) begin
              ccc=v; direct_pending=v[7];
              if(v==8'h07 && !assigned) daa=1;
              if(v==8'h06) begin assigned=0; daa=0; end
            end
          end
          wait(1'b0);
        end
        begin
          forever begin @(sda); if(scl===1) begin restart=!sda; break; end end
        end
      join_any
      disable fork;
      sda_oe=0; requests.put(q);
      if(!restart) begin direct_pending=0; return; end
    end
  endtask

  task automatic serve();
    if(running) $fatal(1,"Responder already active");
    running=1;
    idle();
    forever begin
      wait(rst_n===1);
      fork
        begin forever respond(); end
        wait(rst_n!==1);
      join_any
      disable fork;
      idle();
      reset_epoch++;
    end
  endtask
task automatic hot_join(output bit accepted);
  bit [7:0] h;
  accepted=0; if(assigned) return;
  h=8'h04; wait(scl && sda); sda_out=0; sda_oe=1;
  for(int j=7;j>=0;j--) begin
    @(negedge scl); sda_oe=!h[j]; @(posedge scl);
    if(h[j] && !sda) begin sda_oe=0; return; end
  end
  @(negedge scl); sda_oe=0; @(posedge scl); accepted=sda===0;
endtask
task automatic send_ibi(input byte unsigned payload[$],output bit accepted);
  request_ibi(accepted); if(!accepted) return;
  foreach(payload[i]) begin
    for(int j=7;j>=0;j--) begin
      @(negedge scl); sda_out=payload[i][j]; sda_oe=1; @(posedge scl);
    end
    @(negedge scl); sda_out=0; sda_oe=i+1==payload.size();
    @(posedge scl); if(!sda) break;
  end
  @(negedge scl); sda_oe=0;
endtask
endinterface
