# Managed HDR-BT writes

Use hdr_bt_write with a dynamic address or a group already assigned by the controller. The controller reads HDR-BT and CRC capabilities and compares the selected lane format with the target configuration before bus entry. For a separately configured group it reads each member's group report. A peer without MLANE uses the single-lane default. Configure bus-wide alternate coding before the write. The reference waveform enters HDR-BT through SDR ENTHDR3 and starts the header on the next rising SCL edge. See the [I3C Basic HDR-BT mode entry figures](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=315).

Enable hdr_bt_enable on the responder and enable hdr_bt_crc32_enable if it should accept CRC-32. Wire SDA0 through the existing resolved bus and use hdr_bt_sda_in and the controller's hdr_bt_sda_out and hdr_bt_sda_oe for lanes 1 through 3. The receiver drives the header ACK and CRC verification slots on SDA0. Use a response delay smaller than the reference half period and longer than the controller's modeled release time. Keep exclusive controller ownership for the entire call.

Pass an even number of payload bytes. An empty payload uses the Header followed by HDR Exit and STOP. The responder checks the checksum before verifying the CRC Block. If another receiver terminates at a Data Block transition, the controller skips that Data Block and transmits a terminated CRC Block for the bytes actually sent. The result reports the number of payload bytes clocked, the aggregate CRC verification level and, if seen, termination. For group writes, an aggregate low does not establish acceptance by every member. A responder packet with metadata 40000023h reports the command in id, selected format and CRC width in side, and transfer status in code. The passive monitor can decode HDR-BT before resuming SDR at HDR Exit.

Use the resolved-pins adapter with a free-running reference clock and an exit hold of at least 32 ns. The single-write service submits one message. Use the chain service for multiple messages with controller-driven SCL.

## Target-initiated write termination

Set `hdr_bt_write_block_limit` on a responder to request early termination of private writes after it accepts that many complete Data Blocks. The limit is per message. Zero requests termination at the first Data Block's Transition_Control. The default leaves transfers unrestricted by this policy. A message that finishes within the limit uses its normal CRC path, and a Header-only message has no Data Block to terminate. The limit applies to private direct and group writes, while CCCs use their own command rules.

The target samples Park1 and then drives SDA0 low for the termination slot. The transmitter skips that Data Block and sends a terminated CRC Block. On single and dual lanes, the transmitter drives the next SDA0 bit low and feeds the actual sampled Transition_Control into the CRC. Targets publish `BT_TERMINATED` with the CRC-verified prefix. The controller reports `BT_TERMINATED` when verification is observed and returns the number of payload bytes actually transferred. In a group write, one accepting target can terminate the transfer for the group. The passive monitor can recover the verified prefix and the termination flag. Subsequent HDR Restart messages can continue in the same session.

[MIPI I3C Basic v1.2, Data Blocks and Transition_Control](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=325)

~~~systemverilog

  import i3c_hdr_bt_pkg::*;
  import i3c_topology_pkg::*;

  logic clk,rst_n;
  tri [3:0] sda;
  wire target_out,target_oe;
  i3c_if host(clk,rst_n);
  i3c_responder_if target(clk,rst_n,host.scl,sda[0],target_out,target_oe);
  pullup(sda[0]);
  assign sda[0]=host.sda_oe?host.sda_out:1'bz;
  assign sda[0]=target_oe?target_out:1'bz;
  assign host.sda_in=sda[0];
  assign host.hdr_bt_sda_in=sda[3:1];
  assign target.hdr_bt_sda_in=sda[3:1];
  for(genvar lane=1;lane<4;lane++) begin : wire_lanes
    assign sda[lane]=host.hdr_bt_sda_oe[lane]?host.hdr_bt_sda_out[lane]:1'bz;
  end

  task automatic configure_target();
    ml_formats_t supported;
    supported='0; supported[0]=1; supported[1]=1; supported[3]=1;
    target.hdr_bt_enable=1;
    target.hdr_bt_crc32_enable=1;
    target.group_capacity=2;
    if(!target.configure_mlane(supported,1)) $fatal(1,"Invalid lane policy");
  endtask

  task automatic write_group(input address_t group_addr,output bt_status_t status);
    bt_bytes_t data_bytes;
    int unsigned sent;
    data_bytes='{8'h10,8'h11,8'h12,8'h13};
    host.hdr_bt_write(group_addr,8'h01,32'h01000020,1,data_bytes,30000,40ns,sent,status);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## Managed HDR-BT reads

See [Read I3C HDR-BT payloads with controller clocks and CRC verification](hdr_bt_read.md). Runtime qualification remains NOT_RUN.

## HDR-BT restart chains

See [Chain I3C HDR-BT reads and writes through HDR Restart](hdr_bt_chain.md). Runtime qualification remains NOT_RUN.

## HDR-BT target-driven SCL

See [HDR-BT reads with target-driven SCL](hdr_bt_target_clock.md). Runtime qualification remains NOT_RUN.

## Passive HDR-BT and group inventory

See [Passive HDR-BT monitoring and group inventory](hdr_bt_monitor.md). Runtime qualification remains NOT_RUN.
