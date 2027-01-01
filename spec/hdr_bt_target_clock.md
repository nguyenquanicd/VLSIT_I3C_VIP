# HDR-BT reads with target-driven SCL

Use a resolved SCL net. Enable hdr_bt_resolved_clock on the host and hdr_bt_target_clock_enable on the target. Wire SCL through scl_pin_oe and hdr_bt_scl_oe and connect scl_bus_in to the resolved pin. Configure the target half period and a first-fall delay long enough for the host to observe ACK and release SCL. The host clock timeout covers each expected target edge. The bench supplies prior knowledge that the addressed target supports driving SCL.

Set header.target_clock on an HDR-BT read entry and pass it to hdr_bt_chain. The selected target overlaps the high SCL drive after Park1, asserts SDA0 ACK, and provides the first falling edge. The host still provides the SDA bits for the rest of the Header. The target then drives its data lanes and SCL. At the first rising edge of Transition_Verify the host resumes the high SCL drive and the target releases it before the verification falling edge. See the [MIPI header handoff clarification](https://www.mipi.org/hubfs/I3C-Resources/MIPI-I3C-v1-2-FAQs-public-edition.pdf#page=95) and the [CRC handoff clarification](https://www.mipi.org/hubfs/I3C-Resources/MIPI-I3C-v1-2-FAQs-public-edition.pdf#page=88).

A target without clock support NACKs the clock request. Missing edges return BT_CLOCK_TIMEOUT and the host performs HDR exit recovery. Controller-driven messages can share the same chain. A target-clock read still requires a staged reply. The HDR-BT CCC service documents the supported command subset.

~~~systemverilog

  import i3c_hdr_bt_pkg::*;
  logic clk,rst_n;
  tri scl;
  tri [3:0] sda;
  wire target_out,target_oe;
  i3c_if host(clk,rst_n);
  i3c_responder_if target(clk,rst_n,scl,sda[0],target_out,target_oe);
  pullup (weak1) (scl);
  pullup (weak1) (sda[0]);
  assign scl=host.scl_pin_oe?host.scl:1'bz;
  assign scl=target.hdr_bt_scl_oe?target.hdr_bt_scl_out:1'bz;
  assign host.scl_bus_in=scl;
  assign host.sda_in=sda[0];
  assign host.hdr_bt_sda_in=sda[3:1];
  assign target.hdr_bt_sda_in=sda[3:1];
  assign sda[0]=host.sda_oe?host.sda_out:1'bz;
  assign sda[0]=target_oe?target_out:1'bz;
  for(genvar lane=1;lane<4;lane++) begin : lanes
    assign sda[lane]=host.hdr_bt_sda_oe[lane]?host.hdr_bt_sda_out[lane]:1'bz;
    assign sda[lane]=target.hdr_bt_sda_oe[lane]?target.hdr_bt_sda_out[lane]:1'bz;
  end

  task automatic request_target_clock(output bt_message_results_t results,output bt_status_t status);
    bt_message_t entry;
    bt_messages_t messages;
    entry.header='0; entry.header.address=7'h10; entry.header.command=32'h01000020;
    entry.header.read_en=1; entry.header.target_clock=1; entry.header.disallow_delay=1;
    entry.format=0; entry.max_read_bytes=32;
    messages.push_back(entry);
    host.hdr_bt_chain(messages,30000,40ns,results,status);
  endtask

~~~

Runtime qualification remains NOT_RUN.

## HDR-BT Common Command Codes

See [HDR-BT Common Command Codes](hdr_bt_ccc.md). Runtime qualification remains NOT_RUN.
