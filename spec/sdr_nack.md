# SDR target NACK continuation

Set `p_continue_on_target_nack` on the sequence command or pass `continue_on_target_nack` after the status output of `sdr_train`. The default still stops on the first nonzero message status.

Continuation requires a known high acknowledgement sample on a private address header and a completed STOP. This can occur on the first private header or on the repeated read header of a pointer operation. A broadcast header failure, unknown acknowledgement sample, reset, exhausted arbitration attempts or timeout ends the list. A pointer already sent before a repeated read address NACK may remain visible to the target.

The failed message records code 2 and preserves the pointer and data counts reported by the transfer. Subsequent writes use their own payload slices, and the next message arbitrates again. Time spent on failed messages counts against the shared budget. Completed counts successful messages. After the list finishes, overall status 2 reports one or more continued NACKs. A later terminal failure returns its own status.

The example mixes a direct write, pointer write and pointer read. Event ownership still uses the original zero-based message indices.


~~~systemverilog

  import i3c_vip_pkg::*;
  task automatic example(i3c_agent agent);
    i3c_sdr_train_seq seq=new();
    seq.command.p_targets='{7'h20,7'h21,7'h22};
    seq.command.p_reads='{0,0,1};
    seq.command.p_lengths='{2,3,4};
    seq.command.p_offsets='{0,16'h0100,16'h0200};
    seq.command.p_pointer_bytes='{0,2,2};
    seq.command.p_lsb_first='{0,0,1};
    seq.command.p_outgoing='{8'ha0,8'ha1,8'hb0,8'hb1,8'hb2};
    seq.command.p_attempts=3;
    seq.command.p_budget=4000;
    seq.command.p_continue_on_target_nack=1;
    seq.start(agent.sequencer);
  endtask

~~~


Runtime qualification remains NOT_RUN.
