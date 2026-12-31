# Passive I3C group and reset inventory

Enable address tracking before traffic begins. The monitor uses the observed bus to reconstruct membership. It updates the table for accepted SETGRPA, directed and broadcast RSTGRPA, SETNEWDA and RSTDAA. It cannot inventory transfers before observation began or determine from the address ACK alone whether a Target stored a new membership. The [I3C Basic v1.2 group addressing rules](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=82) describe these commands.

Call lookup_group for the currently observed membership mask. A set bit identifies an observed member's dynamic address. A conflict indicates that the same address is also recorded as a unicast binding. On SDR and HDR-DDR transfers, group_addressed and observed_group_members report the view at the addressed header. assigned_group identifies a SETGRPA assignment inferred from an acknowledged header and valid payload.

The monitor detects the Target Reset Pattern from SDA transitions while SCL is low and its repeated START and STOP suffix. It applies the most recent supported RSTACT selection for each known address within the transaction. After the pattern, it preserves targets explicitly configured for no action and conservatively clears bindings and memberships for other visible targets. The reset_targets mask identifies entries invalidated by the monitor. Discover or read back the topology before using those addresses again. The mask does not establish that a target reset or lost its address. See the [MIPI I3C reset FAQ](https://www.mipi.org/resources/i3c-frequently-asked-questions).

The monitor emits a target_reset_pattern item on the transfer analysis path. As with inventory observations, enable en_monitor_ap to receive it on the public transfers port.

~~~systemverilog

  import i3c_vip_pkg::*;

  function automatic void configure_monitor(i3c_cfg cfg,virtual i3c_if bus);
    cfg.vif=bus;
    cfg.mode=UVM_PASSIVE;
    cfg.track_addresses=1;
  endfunction

  function automatic bit inspect_group(i3c_agent agent,input bit [6:0] address,
                                       output bit [127:0] members,output bit conflict);
    return agent.monitor.lookup_group(address,members,conflict);
  endfunction

  function automatic bit observe_reset(i3c_transfer item,output bit [127:0] invalidated);
    invalidated=item.reset_targets;
    return item.target_reset_pattern;
  endfunction

~~~


Runtime qualification remains NOT_RUN.
