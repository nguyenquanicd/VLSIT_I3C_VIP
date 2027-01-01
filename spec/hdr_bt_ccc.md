# HDR-BT Common Command Codes

Enable hdr_bt_ccc_enable together with hdr_bt_enable. Call hdr_bt_ccc for broadcast or directed ENTAS0 through ENTAS3 and SETMWL, or for directed GETMWL. The HDR-BT event and read-limit service adds ENEC, DISEC, SETMRL and GETMRL. Set length_limits_enable on a target to apply and report its write limit. A broadcast supplies one endpoint with address 7Eh. Directed operations use a queue of assigned addresses and formats. ENTASx and SETMWL accept a group address for a directed write. GETMWL uses an assigned dynamic address.

The Indicator uses the common packing for the selected coding. A Direct CCC then sends a Selector after each HDR Restart. The Selector carries the destination address and uses common header packing. Any Data and CRC blocks use the selected endpoint format. Broadcast data uses common packing. ENTASx, the Direct Indicator and the Direct termination marker have no data or CRC block. The target applies ENTAS to its existing bus activity hint and SETMWL to the configured length policy. GETMWL returns its current two-byte value.

An accepted HDR-BT ENTAS also arms the optional [Target wake-latency model](handoff_preparation.md#target-wake-latency-after-entas) for the next SDR address train.

Pass generic messages in following to continue after the command. A Direct CCC followed by generic messages uses the unacknowledged 7Eh/read marker. Ending the chain exits HDR directly. Results are ordered by wire blocks, including the Indicator, Selectors and any termination marker. Broadcast acceptance is aggregate. Confirm supported participants before using broadcast on a mixed bus.

The managed API uses controller-driven SCL and CRC-16 for its CCC segments. The supported commands are a subset of HDR-mode CCCs. See [HDR-BT CCC framing and end procedures](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=336).

~~~systemverilog

  import i3c_hdr_bt_pkg::*;

  task automatic update_limit(virtual i3c_if host,
                              output bt_message_results_t results,output bt_status_t status);
    bt_ccc_endpoints_t endpoints;
    bt_messages_t next_messages;
    bt_message_t next_read;
    endpoints.push_back('{7'h10,8'h00,16'd128});
    next_read.header='0;
    next_read.header.address=7'h10;
    next_read.header.command=32'h01000020;
    next_read.header.read_en=1;
    next_read.header.disallow_delay=1;
    next_read.format=8'h00;
    next_read.max_read_bytes=32;
    next_messages.push_back(next_read);
    host.hdr_bt_ccc(8'h89,8'h00,endpoints,next_messages,30000,40ns,results,status);
  endtask

~~~

Runtime qualification remains NOT_RUN.

## HDR-BT event and read-limit commands

See [HDR-BT event and read-limit commands](hdr_bt_event_limits.md). Runtime qualification remains NOT_RUN.

## Group membership in HDR-BT

See [Group membership in HDR-BT](hdr_bt_groups.md). Runtime qualification remains NOT_RUN.

## HDR-BT target information queries

See [HDR-BT target information queries](hdr_bt_queries.md). Runtime qualification remains NOT_RUN.

## HDR-BT MLANE queries

See [HDR-BT MLANE queries](hdr_bt_mlane_get.md). Runtime qualification remains NOT_RUN.

## HDR-BT topology announcements

See [HDR-BT topology announcements](hdr_bt_topology.md). Runtime qualification remains NOT_RUN.

## HDR-BT bus context announcements

See [HDR-BT bus context announcements](bus_context.md#hdr-bt-broadcast-context). Runtime qualification remains NOT_RUN.

## HDR-BT reset action reads

See [Read I3C reset action and recovery timing in HDR-BT](hdr_bt_reset_reads.md). Runtime qualification remains NOT_RUN.

## SDR and HDR-BT exchange timing commands

See [I3C exchange timing commands in SDR and HDR-BT](exchange_timing_cccs.md). Runtime qualification remains NOT_RUN.
