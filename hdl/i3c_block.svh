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
