// SPDX-License-Identifier: Apache-2.0


task automatic transfer_block(
  input int unsigned addr, read_en, broadcast,
  inout logic [31:0] words[$],
  input logic [31:0] masks[$],
  output logic [31:0] responses[$],
  output int unsigned status
);
  status=0; responses.delete();
  begin : execute_block
  logic ack,tbit;
  bit [6:0] target;
  if(addr>127 || (broadcast && read_en) || !words.size()) begin status=1; return; end
  target=broadcast?7'h7e:addr[6:0];
  if(sda_in!==1) begin status=3; return; end
  sda_out=0; sda_oe=1; tick(); scl=0;
  for(int i=6;i>=0;i--) sdr(target[i],0);
  sdr(read_en[0],0); sda_oe=0; tick(); scl=1; tick(); ack=sda_in; scl=0;
  if(ack!==0) status=2;
  else if(!read_en) begin
    foreach(words[i]) begin
      for(int j=7;j>=0;j--) sdr(words[i][j],1);
      sdr(~^words[i][7:0],1);
    end
  end else begin
    foreach(words[i]) begin
      words[i]=0;
      for(int j=7;j>=0;j--) begin tick(); scl=1; tick(); words[i][j]=sda_in; scl=0; end
      tick(); scl=1; tick(); tbit=sda_in; responses.push_back(words[i]);
      if(tbit!==1 || i==words.size()-1) begin
        sda_oe=1; sda_out=0; tick(); scl=0; break;
      end
      scl=0;
    end
  end
  sda_out=0; sda_oe=1; tick(); scl=1; tick(); sda_oe=0; tick();
  end
endtask


task automatic start_header(input bit [7:0] h, output bit ack);
  sda_oe=0; tick(); scl=1; tick(); sda_out=0; sda_oe=1; tick(); scl=0;
  for(int i=7;i>=0;i--) sdr(h[i],0);
  sda_oe=0; tick(); scl=1; tick(); ack=sda_in===0; scl=0;
endtask
task automatic stop_bus();
  sda_oe=1; sda_out=0; tick(); scl=1; tick(); sda_oe=0; tick();
endtask
task automatic ccc_write(input bit [7:0] cmd,input bit [6:0] dest,
                         input bit [7:0] payload[$],output bit ack);
  start_header(8'hfc,ack);
  if(ack) begin
    for(int j=7;j>=0;j--) sdr(cmd[j],1);
    sdr(~^cmd,1);
    if(cmd[7]) start_header({dest,1'b0},ack);
    if(ack) foreach(payload[i]) begin
      for(int j=7;j>=0;j--) sdr(payload[i][j],1);
      sdr(~^payload[i],1);
    end
  end
  stop_bus();
endtask
task automatic assign_addresses(input bit [6:0] addresses[$],
                                output logic [63:0] identities[$]);
  bit ack;
  logic [63:0] identity;
  bit [7:0] v;
  identities.delete(); start_header(8'hfc,ack);
  if(ack) begin
    v=8'h07;
    for(int i=7;i>=0;i--) sdr(v[i],1);
    sdr(~^v,1);
    foreach(addresses[i]) begin
      start_header(8'hfd,ack); if(!ack) break;
      for(int k=63;k>=0;k--) begin
        tick(); scl=1; tick(); identity[k]=sda_in; scl=0;
      end
      v={addresses[i],~^addresses[i]};
      for(int k=7;k>=0;k--) sdr(v[k],0);
      sda_oe=0; tick(); scl=1; tick(); ack=sda_in===0; scl=0;
      if(!ack) break;
      identities.push_back(identity);
    end
  end
  stop_bus();
endtask
// Supply pre-encoded HDR-DDR words including preamble and parity.
task automatic hdr_ddr_edges(input bit bits_out[$],input int unsigned read_edges,
                             output logic bits_in[$]);
  bits_in.delete(); sda_oe=1;
  foreach(bits_out[i]) begin sda_out=bits_out[i]; tick(); scl=!scl; tick(); end
  sda_oe=0;
  repeat(read_edges) begin tick(); scl=!scl; tick(); bits_in.push_back(sda_in); end
endtask
