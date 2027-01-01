# I3C Basic topology exchange for secondary controllers

The active controller can send DEFTGTS (08h) and one DEFGRPA (2Bh) per advertised group. The secondary responder and passive monitor can decode both commands from the bus. The [I3C Basic v1.2 DEFTGTS format](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=118) defines the four-byte structures. The [DEFGRPA format](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=158) defines the member list.

Supply the active controller first in the device list and set its static-address marker to 7Eh. Follow it with the targets, secondary controllers and groups. Provide a controller-capable secondary entry with BCR bits [7:6] set to 01b. Entries use DCR FFh to describe groups, and legacy I²C entries have dynamic address zero, their static address and the LVR in the DCR position. Use zero for unused group fields. The VIP encodes all address padding and write parity.

Call announce_topology with exclusive access to the controller interface. The service validates the full announcement before sending anything. It returns the count of frames sent and stopped. Status 0 means all requested frames were sent. Status 1 is invalid input, 2 is broadcast acquisition failure, 3 is a busy bus and 6 is reset. Broadcast ACK is aggregate. A completed frame cannot establish that each secondary captured it. Reissue the full announcement after discovery, address changes, or adding or removing group addresses. For membership changes in existing groups, pass group_updates_only with the current device list and affected groups. The service sends only those DEFGRPA frames. The caller supplies the inventory and schedules these updates.

Enable capture_topology on the candidate responder before starting serve. The monitor exposes its own advertised_topology with track_addresses enabled. Call snapshot to read the most recent valid DEFTGTS roster. Call lookup_group to read the corresponding descriptor and member mask. complete returns true after the roster and all listed groups have been captured. A new valid roster begins a new snapshot, and malformed parity or framing leaves the last valid data intact. The passive monitor invalidates known affected entries after observed changes. The responder can invalidate memberships for directed changes it accepts, so rely on a fresh announcement for changes to other targets.

The new controller can import this roster after a shared-pin handoff and use the group cache for subsequent data transfers.

~~~systemverilog

  import i3c_topology_pkg::*;
  import i3c_vip_pkg::*;

  task automatic send_topology(virtual i3c_if host);
    device_list_t devices;
    group_list_t groups;
    group_t group_entry;
    int unsigned completed,status;
    devices.push_back('{7'h09,8'h10,8'h40,7'h7e});
    devices.push_back('{7'h10,8'h20,8'h40,7'h00});
    devices.push_back('{7'h11,8'h21,8'h00,7'h00});
    devices.push_back('{7'h30,8'hff,8'h00,7'h00});
    group_entry='{7'h30,8'h21,128'h0};
    group_entry.members[7'h11]=1;
    groups.push_back(group_entry);
    host.announce_topology(devices,groups,completed,status);
  endtask

  function automatic bit read_candidate(virtual i3c_responder_if candidate,
                                         output device_list_t targets);
    return candidate.advertised_topology.complete() &&
           candidate.advertised_topology.snapshot(targets);
  endfunction

  function automatic bit read_observed_group(i3c_agent agent,input address_t address,
                                             output group_t entry);
    return agent.monitor.advertised_topology.lookup_group(address,entry);
  endfunction

~~~


Runtime qualification remains NOT_RUN.

## Controller role negotiation

See [Model I3C controller role requests and GETACCCR offers](controller_role.md). Runtime qualification remains NOT_RUN.

## Shared controller handoff

See [Hand off resolved I3C controller pins and recover through CE3](shared_handoff.md). Runtime qualification remains NOT_RUN.

## HDR-BT topology announcements

See [HDR-BT topology announcements](hdr_bt_topology.md). Runtime qualification remains NOT_RUN.
