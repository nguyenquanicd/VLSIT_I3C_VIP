# MLANE configuration for I3C Basic HDR-BT groups

MLANE uses broadcast opcode 2Dh and direct opcode 9Dh. This implementation supports HDR-BT format selection (23h), format discovery (FFh), reset (7Fh), group capability (9Bh) and group report (9Ch). The monitor exposes the observed MLANE opcode and defining byte when address tracking is enabled. See [I3C Basic v1.2 Table 108](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=419).

Before starting the responder, configure_mlane selects the HDR-BT formats to advertise and whether each group has its own format. The configuration represents 00h, 01h and 03h for Coding 0, 19h and 1Bh for Coding 3, and 3Bh for Coding 7. A newly assigned group starts with the common format for the device's coding. Entering an alternate coding through the dynamic address updates the common group formats. Changing a group affects only that group and requires the same coding as the dynamic address. An alternate coding can be left or changed to a different coding through broadcast configuration or reset. See the [HDR-BT alternate coding rules](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=409).

On the controller, use configure_group_hdr_bt_lanes after assigning the group. It requires separate group configuration and matching format support from every cached member. It sends a directed MLANE write to the group, then reads each member's group report and counts the matching prefix. Status 15 indicates a capability or coding conflict and status 16 indicates a readback mismatch. Status 11 indicates broadcast header acquisition failure. Use configure_hdr_bt_lanes with broadcast and the complete list of HDR-BT participants to change the bus coding. The service checks each participant before transmitting the broadcast and reads back the format afterward. For resolved additional SDA lanes, enable the optional [SDR MLANE connectivity probe](mlane_sdr_connectivity.md) before configuration. A direct selection through this API changes lane count within the current coding. Group configuration or broadcast ACK alone does not establish which targets applied a format.

lookup_hdr_bt_format returns the selected format for an assigned dynamic or group address. Use it to bind a transport implementation to the configuration. The HDR-BT block codec uses this format for lane packing. Managed on-wire writes use the selected unicast or group format. Managed reads use dynamic addresses. See the HDR-BT MLANE query section below for readback within HDR-BT.

~~~systemverilog

  import i3c_topology_pkg::*;
  import i3c_vip_pkg::*;

  function automatic bit configure_peer(virtual i3c_responder_if peer);
    ml_formats_t supported;
    supported='0;
    supported[8'h00]=1;
    supported[8'h01]=1;
    supported[8'h03]=1;
    peer.group_capacity=2;
    return peer.configure_mlane(supported,1);
  endfunction

  task automatic select_dual_group(virtual i3c_if host,input address_t group_addr,
                                   output int unsigned confirmed,status);
    host.configure_group_hdr_bt_lanes(group_addr,8'h01,confirmed,status);
  endtask

  function automatic bit inspect_group_transfer(virtual i3c_responder_if peer,
                                                input address_t group_addr,
                                                output octet_t format);
    return peer.lookup_hdr_bt_format(group_addr,format);
  endfunction

~~~


Runtime qualification remains NOT_RUN.

## HDR-BT block codec

See [Encode and decode I3C HDR-BT blocks across negotiated lanes](hdr_bt_blocks.md). Runtime qualification remains NOT_RUN.

## Managed HDR-BT writes

See [Drive I3C HDR-BT writes from mode entry through target CRC acknowledgement](hdr_bt_write.md). Runtime qualification remains NOT_RUN.

## Managed HDR-BT reads

See [Read I3C HDR-BT payloads with controller clocks and CRC verification](hdr_bt_read.md). Runtime qualification remains NOT_RUN.

## HDR-BT MLANE queries

See [HDR-BT MLANE queries](hdr_bt_mlane_get.md). Runtime qualification remains NOT_RUN.
