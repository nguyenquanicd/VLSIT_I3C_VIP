# Target event control with ENEC and DISEC

Call set_events or use i3c_set_events_seq. Set enable_events for ENEC and clear it for DISEC. Specify bit 0 for IBI, bit 1 for Controller Role Request, and bit 3 for Hot-Join. For broadcast, leave targets empty and supply one mask. For directed service, supply one mask per distinct legal dynamic address. The sequencer grant covers the entire command and all repeated STARTs. See [MIPI I3C Basic 1.2, ENEC and DISEC](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=111).

The controller arbitrates the broadcast header before sending the CCC. If another event wins, it NACKs that event and returns status 7, or status 5 for an unknown header. Status 2 reports a header NACK. Status 3 reports the reference-clock deadline and status 6 reports reset. Completed counts masks serialized before termination. CCC data uses parity, so this count alone gives no confirmation that the target applied the mask.

The responder tracks IBI and Hot-Join enable state independently. Valid broadcast commands update participating targets, including unassigned targets. Valid direct commands affect only selected dynamic targets. The responder waits for the end of the addressed segment before applying a parity-clean, one-byte event mask. Bit 1 controls Controller Role Requests on controller-capable devices. Reserved event bits have no effect.

A disabled event remains queued until it is enabled or its assignment state becomes incompatible. The raw event helpers observe the same gates. Reset clears queued events and restores reset_ibi_enabled and reset_join_enabled, which default to one. The controller event acceptance masks still decide how to reply to incoming requests.

The example disables Hot-Join by broadcast, then enables IBI for two assigned targets.

~~~systemverilog
  import i3c_vip_pkg::*;
  task automatic example(i3c_agent agent);
    i3c_set_events_seq pause_join=new();
    i3c_set_events_seq resume_int=new();
    pause_join.command.p_enable_events=0;
    pause_join.command.p_masks='{8'h08};
    pause_join.command.p_budget=4096;
    pause_join.start(agent.sequencer);
    if(pause_join.command.p_status) return;
    resume_int.command.p_enable_events=1;
    resume_int.command.p_targets='{7'h31,7'h32};
    resume_int.command.p_masks='{8'h01,8'h01};
    resume_int.command.p_budget=4096;
    resume_int.start(agent.sequencer);
  endtask
~~~


Runtime qualification remains NOT_RUN.

## Controller role negotiation

See [Model I3C controller role requests and GETACCCR offers](controller_role.md). Runtime qualification remains NOT_RUN.
