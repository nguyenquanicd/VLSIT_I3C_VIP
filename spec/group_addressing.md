# I3C Basic group addressing and multicast writes

Set `group_capacity` before starting a target. Zero selects the existing unicast response policy. A target with group addressing enabled returns its capacity class in GETCAP2 bits [5:4] for GETCAPS Format 1. The field distinguishes one, two or at least three group addresses. All assigned groups and the target's dynamic address use the same target state and register policy.

| Operation | Behavior |
|---|---|
| `group_capability` | Query GETCAPS Format 1 at the target's dynamic address and return its advertised group capacity code. |
| `assign_group_address` or `i3c_group_address_seq` | Send SETGRPA (9Bh) to each selected dynamic address. The target NACKs when out of slots. The controller reports the accepted prefix in completed and retains those memberships on a later NACK. |
| `reset_group_addresses` | Send RSTGRPA (2Ch broadcast or 9Ch directed). The directed command removes all memberships from one target when addressed by dynamic address or disbands one group when addressed by group address. |
| Private write | The normal SDR write and register-pointer services can use the group address. A group read is rejected. Length and register policies still apply independently at each member. |
| HDR-DDR write | The normal managed or flow DDR write checks every cached member's HDR capability at its dynamic address before using the group address. Use a common preamble and termination policy. The result on the wire is aggregate. |
| Directed multicast CCC | Targets can receive ENEC, DISEC, SETMWL, SETMRL and ENDXFER through group addressing when their corresponding features are enabled. Target interrupts still use the dynamic address. |

For ENDXFER, use [group staging and individual readback](combinations.md#usage) to confirm both the pending and active configurations.

Supply the occupied address mask when assigning a group, including active dynamic and static addresses. The controller reserves its known group addresses during DAA and remap. SETNEWDA moves a member in the controller's membership table without changing its groups. RSTDAA clears the target and controller group tables. A Target Reset Pattern clears group membership on targets that lose their dynamic address, and the controller discards its cached table conservatively. Rebuild the cache before further multicast traffic if reset might have changed membership.

This increment models one active controller and shared-write group members. MLANE now configures and reports separate HDR-BT group formats. The managed HDR-BT write service uses the configured format of the addressed group. See the [MIPI I3C Basic v1.2 public edition](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=82), sections 4.3.4.4, 4.3.7.3.24 and 4.3.7.3.25.

~~~systemverilog

  import i3c_vip_pkg::*;
  logic clk,rst_n;
  tri sda;
  wire a_out,a_oe,b_out,b_oe;
  i3c_if host(clk,rst_n);
  i3c_responder_if target_a(clk,rst_n,host.scl,sda,a_out,a_oe);
  i3c_responder_if target_b(clk,rst_n,host.scl,sda,b_out,b_oe);
  pullup(sda);
  assign host.sda_in=sda;
  assign sda=host.sda_oe?host.sda_out:1'bz;
  assign sda=a_oe?a_out:1'bz;
  assign sda=b_oe?b_out:1'bz;

  task automatic start_targets();
    target_a.group_capacity=2;
    target_b.group_capacity=2;
    target_a.pid=48'h1000_0000_0001;
    target_b.pid=48'h1000_0000_0002;
    fork
      target_a.serve();
      target_b.serve();
    join
  endtask

  // Call after assigning these dynamic addresses through ENTDAA.
  task automatic assign_group(i3c_agent agent);
    i3c_group_address_seq seq=new();
    seq.command.p_targets='{7'h20,7'h21};
    seq.command.p_address=7'h30;
    seq.command.p_occupied[7'h20]=1;
    seq.command.p_occupied[7'h21]=1;
    seq.start(agent.sequencer);
  endtask

  task automatic clear_group(output int unsigned status);
    host.reset_group_addresses(0,7'h30,status);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## Passive group and reset inventory

See [Track I3C group addressing and target reset on the passive bus](passive_group_reset.md). Runtime qualification remains NOT_RUN.

## Secondary controller topology

See [Exchange I3C target and group topology with secondary controllers](secondary_topology.md). Runtime qualification remains NOT_RUN.

## Shared controller handoff

See [Hand off resolved I3C controller pins and recover through CE3](shared_handoff.md). Runtime qualification remains NOT_RUN.

## HDR-BT group lane configuration

See [Configure and read back I3C HDR-BT group formats through MLANE](group_mlane.md). Runtime qualification remains NOT_RUN.

## HDR-BT block codec

See [Encode and decode I3C HDR-BT blocks across negotiated lanes](hdr_bt_blocks.md). Runtime qualification remains NOT_RUN.

## Managed HDR-BT writes

See [Drive I3C HDR-BT writes from mode entry through target CRC acknowledgement](hdr_bt_write.md). Runtime qualification remains NOT_RUN.

## Group membership in HDR-BT

See [Group membership in HDR-BT](hdr_bt_groups.md). Runtime qualification remains NOT_RUN.
