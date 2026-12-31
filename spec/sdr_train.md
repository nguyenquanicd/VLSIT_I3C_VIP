# Ordered SDR message lists

Call sdr_train or use i3c_sdr_train_seq under the active controller. Supply one dynamic target, direction, byte count, offset, pointer width and endian flag per message. Use pointer width zero and offset zero for direct private SDR. Use one through four pointer bytes for register access. Concatenate all write payloads in outgoing and supply no placeholders for reads. The full list is checked before traffic.

Each message arbitrates independently and ends with STOP on normal completion. Within a register read, pointer write and data read use repeated START. The budget covers the whole list. Attempts caps arbitration attempts per message. Use the event masks and allow_join as for register_sdr. The controller can handle a Hot-Join event during arbitration. Address assignment is a separate operation.

Inspect counts, pointers, codes and elapsed_ticks for attempted messages. Incoming flattens read data in execution order. An early target termination can complete a read with fewer bytes than requested. The first nonzero message status stops the list and keeps earlier results. A shared budget exhausted between messages returns status 3. Completed counts messages that returned status zero.

Event headers, codes, lengths and loss positions remain in wire order. Each event_owners entry gives the zero-based index of the message that lost arbitration. Lengths partition event_bytes into individual event payloads. Earlier writes may remain visible after an interrupted list.

~~~systemverilog
  import i3c_vip_pkg::*;
  task automatic example(i3c_agent agent);
    i3c_sdr_train_seq seq=new();
    seq.command.p_targets='{7'h31,7'h32,7'h31};
    seq.command.p_reads='{0,1,1};
    seq.command.p_lengths='{2,1,2};
    seq.command.p_offsets='{64'h1200,0,64'h1200};
    seq.command.p_pointer_bytes='{2,0,2};
    seq.command.p_lsb_first='{0,0,0};
    seq.command.p_outgoing='{8'h12,8'h34};
    seq.command.p_attempts=3; seq.command.p_budget=8192;
    seq.command.p_allowed[7'h32]=1; seq.command.p_with_data[7'h32]=1;
    seq.command.p_max_bytes=8;
    seq.start(agent.sequencer);
  endtask
~~~


Runtime qualification remains NOT_RUN.

## SDR target NACK continuation

See [Continue I3C SDR lists after a private address NACK](sdr_nack.md). Runtime qualification remains NOT_RUN.
