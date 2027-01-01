# Change group membership in HDR-BT

Use hdr_bt_ccc with SETGRPA (9Bh) and one group-address byte per distinct dynamic target. Supply the group address in bits [7:1] with bit 0 clear. Pass the occupied static and dynamic address mask. The controller sends a direct selector and CRC-protected data. A target with separate group formats initializes the new membership to the common format for its HDR-BT coding. The command NACKs a target with no free group slots.

A directed RSTGRPA (9Ch) to a group's address removes the group. The same command to a dynamic address removes that target's memberships. Broadcast RSTGRPA (2Ch) removes known groups and checks HDR-BT CCC support on their cached members before transmission. Both forms use zero data bytes. Broadcast and group acknowledgement levels are aggregate. The controller cache records the expected membership changes for accepted hardware operations. Reconcile it with the actual bus inventory if the responder set is uncertain. See the [MIPI Group Address command formats](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=155).

Supply a following HDR-BT write to a newly assigned group to send data without an intermediate exit. Before entering HDR the controller checks the projected recipients against their supported lane formats. A successful group operation updates the active cache. A failure keeps the accepted prefix and aborts the dependent chain. With HDR-BT decoding enabled the passive monitor tracks observed group CCC effects. Responder notifications also expose the group CCC status.

~~~systemverilog

  import i3c_hdr_bt_pkg::*;

  task automatic assign_then_write(virtual i3c_if host,input bit [127:0] occupied,
       output bt_message_results_t results,output bt_status_t status);
    bt_ccc_endpoints_t targets;
    bt_ccc_payloads_t payloads;
    bt_bytes_t address_byte;
    bt_message_t write_message;
    bt_messages_t following;
    targets.push_back('{7'h10,8'h00,16'h0000});
    targets.push_back('{7'h11,8'h00,16'h0000});
    address_byte='{8'h60};
    payloads.push_back(address_byte);
    payloads.push_back(address_byte);
    write_message.header='0;
    write_message.header.address=7'h30;
    write_message.header.command=32'h00000020;
    write_message.format=8'h00;
    write_message.write_bytes='{8'h11,8'h22};
    following.push_back(write_message);
    host.hdr_bt_ccc(8'h9b,8'h00,targets,following,50000,40ns,results,status,payloads,occupied);
  endtask

~~~

Runtime qualification remains NOT_RUN.

## Passive HDR-BT and group inventory

See [Passive HDR-BT monitoring and group inventory](hdr_bt_monitor.md). Runtime qualification remains NOT_RUN.
