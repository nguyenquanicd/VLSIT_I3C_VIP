# GETSTATUS Format 1

Use `get_status` on the controller or run `i3c_get_status_seq` for a target with a legal assigned dynamic address. The controller sends the directed CCC 90h without a defining byte and reads two octets, most significant first. It checks the expected T bits, and the status word becomes available only after both octets are valid. Status values are 0 for success, 1 for an invalid address, 2 for a NACK, 3 for a busy bus, 4 for invalid response data or termination, and 5 for an unknown ACK sample.

Enable `getstatus_enable` on the responder for automatic Format 1 replies. Configure the vendor byte, activity field and pending interrupt number with `status_vendor`, `status_activity` and `status_pending_irq`. A queued IBI remains visible in the status word even while IBI transmission is disabled. The target reports detected bad write parity through the protocol error bit when automatic status is enabled. A completed status read or reset clears that indication.

On the passive monitor, `get_status_word` validates the decoded segment and returns its 16-bit payload. Enable the existing inventory tracker so directed CCC context is recorded. The command covers Format 1. Alternate defining-byte formats can use the existing external response policy.

See [MIPI I3C and I3C Basic FAQ](https://www.mipi.org/resources/i3c-frequently-asked-questions) and [GETSTATUS field layout](https://www.nxp.com/docs/en/data-sheet/P3T1085UK.pdf#page=16).


~~~systemverilog

  import i3c_vip_pkg::*;
  task automatic read_status(i3c_agent agent,virtual i3c_responder_if peer);
    i3c_get_status_seq seq=new();
    peer.getstatus_enable=1;
    peer.status_activity=2'd2;
    peer.status_vendor=8'h24;
    peer.status_pending_irq=4'd3;
    seq.command.p_dest=7'h21;
    seq.start(agent.sequencer);
  endtask
  function automatic bit decode_status(i3c_transfer item,output logic [15:0] word);
    return item.get_status_word(word);
  endfunction

~~~


Runtime qualification remains NOT_RUN.

## I3C transfer length CCCs

See [Implement I3C read write and IBI length controls](length_cccs.md). Runtime qualification remains NOT_RUN.
