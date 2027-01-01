# Passive I3C dynamic address inventory

Enable track_addresses on i3c_cfg before starting the monitor. The decoder reconstructs state from captured SDR segments independently of controller reservations and target internals. Start before discovery and observe the entire bus. The table covers visible dynamic targets only. It cannot establish that an unobserved address is free.

* The broadcast ENTDAA command arms successive acknowledged arbitration rounds. Each complete 64-bit identity and legal odd-parity address with a target ACK creates a confirmed entry. PID occupies the high 48 bits followed by BCR and DCR. Rejected and incomplete rounds create no binding.
* A parity-valid SETDASA creates a provisional entry with unknown identity. SETNEWDA moves a previously observed identity to the destination provisionally. The directed address ACK precedes the payload, so this change still requires readback. The monitor tracks the proposed destination while the controller separately maintains [conservative reservations](remap.md).
* GETPID starts a new readback set at the specified address. GETBCR and GETDCR complete it. The decoder checks response lengths and continuation bits. A full set confirms a matching identity or learns an unknown one. A mismatch, reused destination or duplicate observed identity sets address_conflict and suppresses confirmation. Treat conflicting entries as uncertain until the topology is re-established.
* RSTDAA, monitor reset and decoder timeout clear the table. Call clear_inventory while idle after a discontinuity. The monitor retains GETPID, GETBCR and GETDCR across repeated target headers. Address changes use one target per command. [Verified HDR-BT identity CCCs](hdr_bt_queries.md#identity-readback) also contribute to readback.

Inspect observed_ccc, assigned_address, target_identity, identity_confirmed and address_conflict on i3c_transfer. Unavailable four-state fields remain unknown. lookup_dynamic returns zero for absent addresses. A present entry can still be provisional or conflicting. Check confirmed before using the returned identity.

~~~systemverilog
  import i3c_vip_pkg::*;
  function automatic void inspect_target(i3c_agent agent,bit [6:0] address);
    logic [63:0] identity;
    bit confirmed;
    if(agent.monitor.lookup_dynamic(address,identity,confirmed) && confirmed)
      $display("Address %h has PID/BCR/DCR %h",address,identity);
  endfunction
~~~


Runtime qualification remains NOT_RUN.

## Passive group and reset inventory

See [Track I3C group addressing and target reset on the passive bus](passive_group_reset.md). Runtime qualification remains NOT_RUN.

## Secondary controller topology

See [Exchange I3C target and group topology with secondary controllers](secondary_topology.md). Runtime qualification remains NOT_RUN.

## Passive HDR-BT and group inventory

See [Passive HDR-BT monitoring and group inventory](hdr_bt_monitor.md). Runtime qualification remains NOT_RUN.
