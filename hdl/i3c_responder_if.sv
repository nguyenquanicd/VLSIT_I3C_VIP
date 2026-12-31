// SPDX-License-Identifier: Apache-2.0
package i3c_responder_pkg;
  timeunit 1ns; timeprecision 1ps;
  class packet;
    longint unsigned ticket;
    int unsigned epoch;
    bit needs_reply;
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
  typedef bit [63:0] policy_key_t;
  packet by_key[policy_key_t][$];
  function automatic void post_key(input policy_key_t k,input packet response);
    packet snapshot;
    if(response==null) $fatal(1,"Null response policy");
    snapshot=new response;
    by_key[k].push_back(snapshot);
  endfunction
  function automatic bit take_key(input policy_key_t k,output packet response);
    if(!by_key.exists(k)) return 0;
    response=by_key[k].pop_front();
    if(!by_key[k].size()) by_key.delete(k);
    return 1;
  endfunction
  bit flush_on_reset=0;
  int unsigned reset_epoch=0;
  task automatic next_reply(output packet p);
    if(blocking_reply) replies.get(p);
    else if(!replies.try_get(p)) p=new();
  endtask

function automatic bit legal_da(input bit [6:0] a);
  return a>=8 && a<120 && !(a inside {7'h3e,7'h5e,7'h6e,7'h76});
endfunction
  bit [6:0] static_addr;
  bit [47:0] pid;
  bit [7:0] bcr,dcr,ccc;
  bit getstatus_enable,getstatus_format1,status_protocol_error;
  bit [7:0] status_vendor;
  bit [1:0] status_activity;
  bit [3:0] status_pending_irq=1;
  typedef struct {
    bit hot;
    byte unsigned payload[$];
    int unsigned retries,attempts;
  } event_request_t;
  event_request_t event_queue[$];
  bit [6:0] dynamic_addr;
  bit assigned,daa,direct_pending;
  bit reset_ibi_enabled=1,reset_join_enabled=1;
  bit ibi_enabled=1,join_enabled=1;
  function automatic bit directed_event_ccc(input byte unsigned code);
    return code inside {8'h80,8'h81};
  endfunction
  task automatic read_byte(output logic [7:0] v);
    for(int j=7;j>=0;j--) begin @(posedge scl); v[j]=sda; end
  endtask
  task automatic request_ibi(output bit accepted);
    bit [7:0] h;
    h={dynamic_addr,1'b1}; accepted=0;
    if(!assigned || !ibi_enabled) return;
    wait(sda && scl);
    if(!assigned || !ibi_enabled) return;
    sda_out=0; sda_oe=1;
    for(int j=7;j>=0;j--) begin
      @(negedge scl); sda_oe=!h[j]; @(posedge scl);
      if(h[j] && !sda) begin sda_oe=0; return; end
    end
    @(negedge scl); sda_oe=0; @(posedge scl); accepted=!sda;
  endtask

  task automatic idle();
    sda_out=0; sda_oe=0; direct_pending=0;
  endtask


  bit enable_hdr=0,write_ack=0,reject_next=0,crc_on_abort=0;
  byte unsigned staged_setting,active_setting,defining_byte;
  int unsigned write_limit=0;
  function automatic logic [1:0] ddr_parity(logic [15:0] word_value);
    return {^(word_value&16'haaaa),~^(word_value&16'h5555)};
  endfunction
  function automatic logic [4:0] ddr_crc(logic [4:0] crc,logic [15:0] word_value);
    for(int i=15;i>=0;i--) begin
      logic feedback;
      feedback=crc[4]^word_value[i]; crc<<=1; if(feedback) crc^=5'h05;
    end
    return crc;
  endfunction
  task automatic edge_bit(input bit drive,input logic value,output logic sample);
    sda_out=value; sda_oe=drive;
    @(scl); sample=sda; #1ps;
  endtask
  // Optional byte store for private SDR and selected HDR-DDR commands.
  typedef longint unsigned reg_addr_t;
  typedef struct {
    reg_addr_t base;
    int unsigned words;
    bit little_endian,read_only;
  } hdr_window_t;
  hdr_window_t hdr_windows[bit [6:0]];
  logic [7:0] registers[reg_addr_t];
  logic [7:0] register_fill='0;
  bit register_mode,register_lsb_first,register_read_only;
  reg_addr_t register_capacity,register_pointer;
  int unsigned pointer_bytes,read_bytes;
  longint unsigned register_reads,register_writes,rejected_writes;

  function automatic void configure_registers(input int unsigned width_bytes,
      input reg_addr_t capacity,input int unsigned max_read,
      input bit lsb_first=0);
    if(running || width_bytes<1 || width_bytes>4 || !capacity ||
       capacity>(64'd1<<(8*width_bytes)) || !max_read || max_read>65535 ||
       hdr_windows.num()) $fatal(1,"Invalid I3C register configuration");
    register_mode=1; register_capacity=capacity; pointer_bytes=width_bytes;
    register_lsb_first=lsb_first; read_bytes=max_read; register_pointer=0;
  endfunction

  function automatic void map_hdr_window(input bit [6:0] command,
      input reg_addr_t base,input int unsigned words,
      input bit little_endian=0,read_only=0);
    if(running || !register_mode || !words || words>65535 ||
       base>=register_capacity || 2*words>register_capacity-base ||
       hdr_windows.exists(command)) $fatal(1,"Invalid I3C HDR window");
    hdr_windows[command]='{base,words,little_endian,read_only};
  endfunction

  function automatic logic [7:0] reg_byte(input reg_addr_t addr);
    return registers.exists(addr)?registers[addr]:register_fill;
  endfunction

  function automatic void finish_private(input packet q);
    reg_addr_t addr;
    if(!q.write) begin
      register_pointer=(register_pointer+q.count)%register_capacity;
      register_reads+=q.count;
      return;
    end
    q.count=q.data.size();
    if(!q.count) return;
    addr=0;
    if(q.count<pointer_bytes) q.code=8;
    if(!q.code) for(int i=0;i<pointer_bytes;i++) begin
      if(register_lsb_first) addr|=reg_addr_t'(q.data[i][7:0])<<(8*i);
      else addr=(addr<<8)|q.data[i][7:0];
    end
    if(!q.code && (addr>=register_capacity ||
       (q.count>pointer_bytes && register_read_only))) q.code=8;
    if(q.code) begin rejected_writes++; return; end
    for(int i=pointer_bytes;i<q.count;i++) begin
      registers[addr]=q.data[i][7:0]; register_writes++;
      addr=(addr+1)%register_capacity;
    end
    register_pointer=addr;
  endfunction

  function automatic void finish_hdr(input packet q,input hdr_window_t win);
    if(!q.write) begin register_reads+=2*q.count; return; end
    if(!q.code && (q.count>win.words || win.read_only || register_read_only)) q.code=8;
    if(q.code) begin rejected_writes++; return; end
    foreach(q.data[i]) begin
      registers[win.base+2*i]=win.little_endian?q.data[i][7:0]:q.data[i][15:8];
      registers[win.base+2*i+1]=win.little_endian?q.data[i][15:8]:q.data[i][7:0];
      register_writes+=2;
    end
  endfunction

  task automatic hdr_target();
    packet q,r;
    logic [19:0] cmd;
    logic [17:0] word_bits;
    logic [9:0] trailer;
    logic first,second,v;
    logic [4:0] crc;
    bit rd,terminated,mapped;
    hdr_window_t win;
    q=new();
    for(int i=19;i>=0;i--) edge_bit(0,0,cmd[i]);
    if(!assigned || cmd[9:3]!==dynamic_addr) begin
      // Stay in HDR until the exit detector sees the four SDA drops.
      wait(1'b0);
    end
    rd=cmd[17]; q.meta=cmd[17:10]; q.address=dynamic_addr; q.write=!rd;
    if(cmd[19:18]!==1 || cmd[1:0]!==ddr_parity(cmd[17:2]) || cmd[0]!==1 ||
       $isunknown(cmd)) q.code=2;
    crc=ddr_crc(31,cmd[17:2]);
    mapped=register_mode && !$isunknown(cmd) && hdr_windows.exists(cmd[16:10]);
    if(mapped) begin
      win=hdr_windows[cmd[16:10]];
      if(rd) begin
        r=new();
        for(int i=0;i<win.words;i++) begin
          logic [7:0] a,b;
          a=reg_byte(win.base+2*i); b=reg_byte(win.base+2*i+1);
          r.data.push_back(win.little_endian?{b,a}:{a,b});
        end
      end else if(win.read_only || register_read_only) q.code=8;
    end else if(rd && !take_key({1'b1,q.meta[7:0],q.address[6:0]},r)) next_reply(r);
    edge_bit(0,0,first);
    if((rd || write_ack) && (reject_next || q.code || (rd && !r.data.size()))) begin
      reject_next=0; edge_bit(0,0,v); q.code=6; notify_request(q); return;
    end
    edge_bit(rd || write_ack,0,second);
    if(first!==1 || second!==0) q.code=1;
    if(rd) begin
      foreach(r.data[k]) begin
        if(k) begin
          edge_bit(1,1,v); edge_bit(0,0,second);
          if(second===0) begin terminated=1; break; end
        end
        word_bits={r.data[k][15:0],ddr_parity(r.data[k][15:0])};
        for(int j=17;j>=0;j--) edge_bit(1,word_bits[j],v);
        crc=ddr_crc(crc,r.data[k][15:0]); q.data.push_back(r.data[k][15:0]);
      end
      if(!terminated) begin edge_bit(1,0,v); edge_bit(1,1,v); end
      if(!terminated || crc_on_abort) begin
        trailer={4'hc,crc,1'b1};
        for(int j=9;j>=0;j--) begin
          edge_bit(!terminated || j<6,trailer[j],v);
          if(terminated && j>=6 && v!==trailer[j]) q.code=3;
        end
      end
    end else begin
      forever begin
        for(int j=17;j>=0;j--) edge_bit(0,0,word_bits[j]);
        if($isunknown(word_bits) || word_bits[1:0]!==ddr_parity(word_bits[17:2])) q.code=2;
        crc=ddr_crc(crc,word_bits[17:2]); q.data.push_back(word_bits[17:2]);
        edge_bit(0,0,first);
        terminated=first && write_limit && q.data.size()>=write_limit;
        edge_bit(terminated,0,second);
        if(!first || terminated) break;
        if(second!==1) q.code=1;
      end
      if(!terminated || crc_on_abort) begin
        for(int j=9;j>=0;j--) edge_bit(0,0,trailer[j]);
        if(trailer!=={4'hc,crc,1'b1}) q.code=3;
      end
    end
    sda_oe=0; q.count=q.data.size();
    if(terminated && !q.code) q.code=7;
    if(mapped) finish_hdr(q,win);
    notify_request(q);
  endtask
  task automatic respond();
    packet q,r;
    do @(negedge sda); while(scl!==1);
    forever begin
      logic [7:0] h,v;
      bit restart,enter_hdr,read_turnaround,private_regs;
      enter_hdr=0;
      q=new(); restart=0; read_turnaround=0;
      read_byte(h); q.address=h[7:1]; q.write=!h[0];
      if(h==8'hfc) begin daa=0; direct_pending=0; getstatus_format1=0; end
      if($isunknown(h) || !(h==8'hfc || (h==8'hfd && daa && !assigned) ||
          (direct_pending && ccc==8'h87 && !assigned && !h[0] &&
           static_addr>=8 && static_addr<120 && h[7:1]==static_addr) ||
          (assigned && h[7:1]==dynamic_addr && !(direct_pending && ccc==8'h87) &&
           !(direct_pending && directed_event_ccc(ccc) && h[0]) &&
           !(direct_pending && getstatus_enable && getstatus_format1 && !h[0])))) begin
        @(negedge scl);
        // A different target may be first in a directed identity read.
        // Keep the CCC until the next repeated START or a terminating STOP.
        if(direct_pending && ((ccc inside {8'h8d,8'h8e,8'h8f}) || directed_event_ccc(ccc) ||
                              (getstatus_enable && getstatus_format1)) &&
           !$isunknown(h)) begin
          forever begin
            @(sda);
            if(scl===1) begin restart=sda===0; break; end
          end
          if(restart) continue;
        end
        direct_pending=0; return;
      end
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
        if((^v)===1 && legal_da(v[7:1])) begin
          dynamic_addr=v[7:1]; assigned=1; daa=0; sda_oe=1;
          @(posedge scl); @(negedge scl); sda_oe=0;
        end else q.code=2;
        q.data.push_back(v); notify_request(q); return;
      end
      private_regs=register_mode && assigned && h[7:1]==dynamic_addr &&
                   h[7:1]!=7'h7e && !direct_pending;
      if(direct_pending && h[7:1]!=7'h7e) begin
        q.meta=ccc;
        direct_pending=(ccc inside {8'h8d,8'h8e,8'h8f}) || directed_event_ccc(ccc) ||
                       (getstatus_enable && getstatus_format1);
      end
      fork
        begin
          if(h[0]) begin
            if(private_regs) begin
              r=new();
              for(int i=0;i<read_bytes;i++)
                r.data.push_back(reg_byte((register_pointer+i)%register_capacity));
            end else if(q.meta inside {8'h8d,8'h8e,8'h8f}) begin
              r=new();
              case(q.meta)
                8'h8d: for(int i=5;i>=0;i--) r.data.push_back(pid[i*8+:8]);
                8'h8e: r.data.push_back(bcr);
                8'h8f: r.data.push_back(dcr);
              endcase
            end else if(getstatus_enable && getstatus_format1 && q.meta==8'h90) begin
              bit pending_ibi;
              foreach(event_queue[i]) if(!event_queue[i].hot) pending_ibi=1;
              r=new(); r.data.push_back(status_vendor);
              r.data.push_back({status_activity,status_protocol_error,1'b0,
                                (pending_ibi?status_pending_irq:4'h0)});
            end else if(enable_hdr && q.meta==8'he0) begin
              r=new(); r.data.push_back(1);
            end else if(enable_hdr && q.meta==8'h92 && defining_byte=='hf7) begin
              r=new(); r.data.push_back(active_setting);
            end else if(!take_key({1'b0,q.meta[7:0],q.address[6:0]},r)) next_reply(r);
            foreach(r.data[i]) begin
              sda_oe=1;
              for(int j=7;j>=0;j--) begin sda_out=r.data[i][j]; @(posedge scl); @(negedge scl); end
              read_turnaround=1;
              sda_out=0; sda_oe=(i==r.data.size()-1);
              @(posedge scl); @(negedge scl);
              read_turnaround=0;
              q.data.push_back(r.data[i][7:0]); q.count++;
              if(sda!==1) begin
                if(i+1<r.data.size()) q.code=4;
                sda_oe=0; break;
              end
              sda_oe=0;
            end
          end else forever begin
            read_byte(v); @(posedge scl);
            if($isunknown(v) || sda!==~^v) begin
              q.code=2;
              if(getstatus_enable && assigned) status_protocol_error=1;
            end
            q.data.push_back(v);
            if(h==8'hfc && q.data.size()>1) getstatus_format1=0;
            if(enable_hdr && h==8'hfc && q.data.size()==2) defining_byte=v;
            if(enable_hdr && ((q.meta==8'h92 && q.data.size()==1) ||
               (h==8'hfc && ccc=='h12 && q.data.size()==3)) && !q.code) begin
              if(defining_byte=='hf7) staged_setting=v;
              if(defining_byte=='haa && v=='haa) begin
                active_setting=staged_setting;
                crc_on_abort=active_setting[7:6]==1;
              end
            end
            if((q.meta inside {8'h87,8'h88}) && q.data.size()==1) begin
              if(!q.code && !$isunknown(v) && !v[0] && legal_da(v[7:1])) begin
                dynamic_addr=v[7:1]; assigned=1; daa=0;
              end else q.code=2;
            end
            if(h==8'hfc && q.data.size()==1 && !q.code && !$isunknown(v)) begin
              ccc=v; direct_pending=v[7];
              getstatus_format1=v==8'h90;
              if(enable_hdr && v==8'h20 && !q.code) begin
                @(negedge scl); enter_hdr=1; break;
              end
              if(v==8'h07 && !assigned) daa=1;
              if(v==8'h06) begin assigned=0; daa=0; end
            end
          end
          if(!enter_hdr) wait(1'b0);
        end
        begin
          forever begin
            @(sda);
            if(scl===1 && !read_turnaround) begin restart=!sda; break; end
          end
        end
      join_any
      disable fork;
      sda_oe=0;
      if(private_regs) finish_private(q);
      if(getstatus_enable && getstatus_format1 && !q.write && q.meta==8'h90 &&
         q.count==2 && !q.code) status_protocol_error=0;
      if(q.write && !enter_hdr && ((h==8'hfc && q.data.size() && q.data[0] inside {8'h00,8'h01}) ||
              (h!=8'hfc && directed_event_ccc(q.meta[7:0])))) begin
        int mask_index;
        byte unsigned event_mask;
        bit enable_events;
        mask_index=(h==8'hfc) ? 1 : 0;
        if(h==8'hfc) q.meta=q.data[0];
        enable_events=!q.meta[0];
        if(q.data.size()!=mask_index+1) q.code=2;
        if(!q.code) begin
          event_mask=q.data[mask_index][7:0];
          if(event_mask[0]) ibi_enabled=enable_events;
          if(event_mask[3]) join_enabled=enable_events;
        end
      end
      notify_request(q);
      if(enter_hdr) begin
        fork
          hdr_target();
          begin
            int drops;
            drops=0;
            while(drops<4) begin
              @(negedge sda or posedge scl);
              if(scl===1) drops=0; else drops++;
            end
          end
        join_any
        disable fork;
        sda_oe=0;
        // A short or rejected command may finish before the exit pattern.
        wait(scl===1 && sda===1); return;
      end
      if(!restart) begin direct_pending=0; return; end
    end
  endtask

  // Single owner for normal target traffic and queued target requests.
  bit event_busy;
  int unsigned free_ticks=3,event_budget=0;
  longint unsigned event_timeouts;
  longint unsigned arbitration_losses,event_nacks,accepted_events;
  always @(sda or negedge rst_n) begin
    if(rst_n!==1) event_busy=0;
    else if(scl===1 && !$isunknown(sda)) event_busy=!sda;
  end

  function automatic bit queue_event(input bit hot,input byte unsigned payload[$],
                                     input int unsigned retries=0);
    event_request_t e;
    if((hot && payload.size()) || hot==assigned) return 0;
    e.hot=hot; e.payload=payload; e.retries=retries; e.attempts=0;
    event_queue.push_back(e); return 1;
  endfunction

  task automatic await_event();
    int unsigned stable;
    stable=0;
    forever begin
      @(posedge clk);
      while(event_queue.size() && event_queue[0].hot==assigned)
        void'(event_queue.pop_front());
      if(!event_queue.size() || event_busy || scl!==1 || sda!==1 ||
         event_queue[0].hot==assigned || (event_queue[0].hot ? !join_enabled :
           (!ibi_enabled || !legal_da(dynamic_addr)))) begin
        stable=0; continue;
      end
      stable++;
      if(stable>=(free_ticks?free_ticks:1)) return;
    end
  endtask

  task automatic emit_event();
    packet notice;
    event_request_t e;
    bit [7:0] h;
    bit lost,ack;
    e=event_queue[0]; e.attempts++;
    h=e.hot?8'h04:{dynamic_addr,1'b1};
    notice=new(); notice.address=h[7:1]; notice.meta={24'h800000,h};
    notice.id=e.attempts; notice.write=e.hot;
    // Sample all contenders on the same reference edge before asserting SDA.
    #1ps;
    sda_out=0; sda_oe=1;
    for(int j=7;j>=0;j--) begin
      @(negedge scl); sda_oe=!h[j]; @(posedge scl);
      if(sda!==h[j]) begin lost=1; sda_oe=0; break; end
    end
    if(lost) begin
      arbitration_losses++; notice.code=3;
    end else begin
      @(negedge scl); sda_oe=0; @(posedge scl); ack=sda===0;
      if(!ack) begin event_nacks++; notice.code=2; end
      else begin
        accepted_events++;
        @(negedge scl);
        foreach(e.payload[i]) begin
          bit last;
          last=i+1==e.payload.size();
          for(int j=7;j>=0;j--) begin
            sda_oe=1; sda_out=e.payload[i][j]; @(posedge scl); @(negedge scl);
          end
          notice.data.push_back(e.payload[i]); notice.count++;
          sda_out=0; sda_oe=last;
          @(posedge scl); @(negedge scl);
          if(!last && sda!==1) begin notice.code=4; break; end
          sda_oe=0;
        end
      end
    end
    sda_oe=0; sda_out=0;
    if(!ack && e.attempts<=e.retries) event_queue[0]=e;
    else void'(event_queue.pop_front());
    notify_request(notice);
  endtask

  task automatic serve_one();
    bit claim;
    fork
      respond();
      begin await_event(); claim=1; end
    join_any
    disable fork;
    if(claim) begin
      if(!event_budget) emit_event();
      else begin
        bit finished;
        fork
          begin emit_event(); finished=1; end
          repeat(event_budget) @(posedge clk);
        join_any
        disable fork;
        if(!finished) begin
          packet q;
          event_request_t abandoned;
          sda_oe=0; sda_out=0;
          abandoned=event_queue.pop_front();
          event_timeouts++;
          q=new(); q.address=abandoned.hot?7'h02:dynamic_addr;
          q.meta={24'h800000,q.address[6:0],!abandoned.hot};
          q.code=5; q.id=abandoned.attempts+1; q.write=abandoned.hot;
          notify_request(q);
        end
      end
    end
  endtask

  task automatic serve();
    if(running) $fatal(1,"Responder already active");
    running=1;
    ibi_enabled=reset_ibi_enabled; join_enabled=reset_join_enabled;
    idle();
    forever begin
      wait(rst_n===1);
      fork
        begin forever serve_one(); end
        wait(rst_n!==1);
      join_any
      disable fork;
      idle();
      daa=0; assigned=0; dynamic_addr=0; event_queue.delete();
      getstatus_format1=0; status_protocol_error=0;
      ibi_enabled=reset_ibi_enabled; join_enabled=reset_join_enabled;
      register_pointer=0;
      arbitration_losses=0; event_nacks=0; accepted_events=0; event_timeouts=0;
      reset_epoch++;
      if(flush_on_reset) discard_queued();
    end
  endtask
task automatic hot_join(output bit accepted);
  bit [7:0] h;
  accepted=0; if(assigned || !join_enabled) return;
  h=8'h04; wait(scl && sda);
  if(assigned || !join_enabled) return;
  sda_out=0; sda_oe=1;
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
      if(i==0 || j!=7) @(negedge scl);
      sda_out=payload[i][j]; sda_oe=1; @(posedge scl);
    end
    @(negedge scl); sda_out=0; sda_oe=i+1==payload.size();
    @(posedge scl); @(negedge scl);
    if(sda!==1 || i+1==payload.size()) begin sda_oe=0; return; end
  end
  sda_oe=0;
endtask

  longint unsigned last_ticket=0;
  task automatic notify_request(input packet q,input bit reactive=0);
    packet snapshot;
    last_ticket++;
    q.ticket=last_ticket; q.epoch=reset_epoch;
    q.needs_reply=reactive;
    snapshot=new q;

    requests.put(snapshot);
  endtask
  function automatic void discard_queued();
    packet old;
    by_key.delete();
    while(requests.try_get(old)) begin end
    while(replies.try_get(old)) begin end

  endfunction
endinterface
