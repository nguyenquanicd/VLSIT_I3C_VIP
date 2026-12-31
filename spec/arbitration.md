# Controller SDR traffic with target requests

Use arbitrated_sdr on i3c_if or i3c_arbitrated_sdr_seq on the active sequencer. Provide one clock owner, a resolved SDA line and an idle bus or a pending target START. Configure [target events](events.md) and private read replies before issuing the command.

~~~systemverilog
  import i3c_vip_pkg::*;
  task automatic write_after_events(i3c_agent agent);
    i3c_arbitrated_sdr_seq s=new();
    s.command.p_dest=7'h32;
    s.command.p_outgoing='{8'h10,8'h42};
    s.command.p_allowed[7'h21]=1;
    s.command.p_with_data[7'h21]=1;
    s.command.p_allow_join=1; s.command.p_max_bytes=4;
    s.command.p_attempts=4; s.command.p_budget=4096;
    s.start(agent.sequencer);
    $display("result %0d private bytes %0d events %p losses %p",
      s.command.status,s.command.p_transferred,s.command.p_event_headers,
      s.command.p_loss_bits);
  endtask
~~~

## Bus ownership

The controller proposes the open-drain 7Eh write header. If a target has already pulled SDA low, the controller leaves SDA released and samples the full event header. If the controller loses a bit during arbitration, it releases SDA, retains the sampled prefix and supplies the remaining clocks. The event policy applies to the winning header. The controller completes the event and STOP before retrying. For accepted Hot-Join, use the recorded header to schedule address discovery separately.

A winning broadcast header requires ACK. A repeated START then addresses dest for the private operation. Set rd and read_count for reads, or supply outgoing for writes. The controller checks input geometry before taking ownership. A target may end the read early. transferred counts actual private data bytes. The receiver terminates an offered continuation when read_count is reached. The monitor records terminated at this T-bit and the responder reports code 4 for early termination.

## Attempts and results

attempts includes the initial attempt. Only event arbitration consumes a retry. A broadcast or private NACK, bad sample, timeout or interrupted payload stops the service without replay. budget covers all attempts and events in reference clocks. Configure the UVM watchdog above that limit. An interrupted write may already have side effects.

* event_headers, event_lengths, event_codes and loss_bits have one entry per event in wire order. Loss indices 7 through 0 identify the physical header bit. Value 8 means the target started first.
* event_bytes concatenates the event payloads. Slice it using event_lengths. incoming contains only private read bytes. An early event termination retains its received prefix.
* Event codes follow receive_event. The overall status describes the private command. Values 0, 1, 2, 3, 5, 6 and 7 mean completion, invalid arguments, address NACK, budget expiry, unknown sample, direct reset and attempts exhausted.
* The older retry_header entry point cannot return event data. On arbitration loss it now clocks the remaining header, NACKs the event and sends STOP. Choose the managed service when the controller should accept events.

This service covers private SDR traffic. An event arriving while a different controller already owns the clock is outside this single-controller interface. Runtime qualification is pending.

## Incremental discovery

See [Hot-Join and discovery](join_discovery.md) for event arbitration, bounded assignment and partial reservations.

## Mixed SDR message lists

See [Schedule pointer and direct I3C SDR messages with one deadline](sdr_train.md). Runtime qualification remains NOT_RUN.

## SDR target NACK continuation

See [Continue I3C SDR lists after a private address NACK](sdr_nack.md). Runtime qualification remains NOT_RUN.
