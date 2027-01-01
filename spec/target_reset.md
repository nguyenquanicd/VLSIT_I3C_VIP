# I3C Basic RSTACT and Target Reset Pattern

Enable `target_reset_enable` on the responder before serving. The detector observes resolved SDA and SCL independently of SDR and HDR transaction handling. It recognizes fourteen SDA transitions while SCL is low, followed by Repeated START and STOP. Each pattern edge observes the 32 ns minimum hold. An interrupted or overlong sequence does not reset the target.

| Controller operation | Effect |
|---|---|
| `target_reset` with no actions | Send the reset pattern without RSTACT. |
| `target_reset` with a broadcast action | Send Broadcast RSTACT (2Ah) and the pattern in one frame. Values 00h, 01h and 02h select no action, peripheral reset and whole-target reset. |
| `target_reset` with per-target actions | Send Direct RSTACT (9Ah) before each addressed target. To reset only the listed targets, set broadcast action 00h and assign the desired action to each selected address. |
| `rstact_read` | Read the configured action with selectors 00h to 02h, or the encoded recovery time with selectors 81h and 82h. |
| `i3c_target_reset_seq` | Use the same controller service through the UVM sequencer. |

The default action is a peripheral reset. The VIP retains the dynamic address on a peripheral reset by default. Set `peripheral_reset_keeps_address=0` to exercise a target that loses the address. When whole-target reset is supported, it clears the dynamic address and restores I3C peripheral configuration. Rediscover addresses before issuing further private traffic. An unconfigured reset can escalate after a previous peripheral reset if there is no intervening accepted RSTACT or addressed GETSTATUS. The responder reports the action in the first side word of an observation with meta 4000002Ah.

The responder blocks traffic for its configured recovery interval. Defaults are 1 ms for peripheral reset and 1 s for whole-target reset. If you configure custom recovery delays, set their advertised return-time bytes to the corresponding I3C encoding. The controller service returns after STOP. It reports a conflicting arbitrable header and completes that request with a NACK, so a higher-level controller can use its normal event policy before retrying.

This models I3C protocol state. Debug Network Adaptor resets, linked Virtual Target detection and application-level reset domains remain separate. See the [MIPI I3C Basic v1.2 public edition](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=176), sections 4.3.7.3.23 and 4.3.9.

~~~systemverilog

  import i3c_vip_pkg::*;
  logic clk,rst_n;
  tri sda;
  wire peer_out,peer_oe;
  i3c_if host(clk,rst_n);
  i3c_responder_if peer(clk,rst_n,host.scl,sda,peer_out,peer_oe);
  pullup(sda);
  assign host.sda_in=sda;
  assign sda=host.sda_oe?host.sda_out:1'bz;
  assign sda=peer_oe?peer_out:1'bz;

  task automatic start_target();
    peer.target_reset_enable=1;
    peer.whole_target_reset_supported=1;
    peer.serve();
  endtask

  task automatic reset_only_target(input bit[6:0] address,output int unsigned status);
    bit [6:0] selected[$];
    byte unsigned actions[$];
    selected.push_back(address);
    actions.push_back(8'h01);
    host.target_reset(1,8'h00,selected,actions,40ns,status);
  endtask

  task automatic reset_selected_via_sequence(i3c_agent agent,input bit[6:0] address);
    i3c_target_reset_seq seq=new();
    seq.command.p_use_broadcast=1;
    seq.command.p_broadcast_action=8'h00;
    seq.command.p_targets.push_back(address);
    seq.command.p_actions.push_back(8'h01);
    seq.start(agent.sequencer);
  endtask

  task automatic read_whole_reset_time(input bit[6:0] address,
      output logic [7:0] value,output int unsigned status);
    host.rstact_read(address,8'h82,value,status);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## Group addresses and multicast writes

See [Implement I3C group addressing and multicast writes](group_addressing.md). Runtime qualification remains NOT_RUN.

## Passive group and reset inventory

See [Track I3C group addressing and target reset on the passive bus](passive_group_reset.md). Runtime qualification remains NOT_RUN.

## HDR-BT reset action reads

See [Read I3C reset action and recovery timing in HDR-BT](hdr_bt_reset_reads.md). Runtime qualification remains NOT_RUN.
