# I3C transfer length CCCs

Use `i3c_length_limit_seq` or the direct `length_limit` task. Select maximum read length with `p_read_limit` or maximum write length with it clear. Set `p_query` for a directed Get. For Set, supply a destination or select broadcast. Read and write limits use two bytes with the most significant byte first. `p_include_ibi` appends the optional IBI payload limit to SETMRL. Zero IBI limit means unlimited. A directed GETMRL accepts two or three bytes and reports whether the optional value arrived.

Enable `length_limits_enable` on the responder. Configure the reset values and supported minimum and maximum lengths before starting it. Unsupported Set payloads leave the current configuration unchanged. Read back a setting if the controller needs confirmation after Set because the address ACK alone does not report whether the target accepted the payload. The target provides the optional GETMRL byte when its BCR advertises IBI payloads.

The target ends private SDR read data at its active read limit. It reports an overlength private SDR write and suppresses the built-in register-storage commit. It applies the negotiated IBI byte limit when emitting an IBI data payload. Hardware reset restores the configured limits. The constraint applies to the built-in private SDR and IBI paths. HDR and separate content-specific extended CCC policies retain their own limits.

The passive transfer accessor `get_length_word` decodes GETMWL or GETMRL data and validates the number of bytes and T bits. Enable address tracking to retain directed CCC context.

See the [I3C Basic 1.2 length CCC definitions](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=116) and [MIPI I3C FAQ](https://www.mipi.org/resources/i3c-frequently-asked-questions).


~~~systemverilog

  import i3c_vip_pkg::*;
  task automatic example(i3c_agent agent,virtual i3c_responder_if peer);
    i3c_length_limit_seq seq=new();
    peer.length_limits_enable=1;
    peer.bcr[2]=1;
    seq.command.p_dest=7'h21;
    seq.command.p_read_limit=1;
    seq.command.p_length=32;
    seq.command.p_include_ibi=1;
    seq.command.p_ibi_length=6;
    seq.start(agent.sequencer);
    seq=new();
    seq.command.p_dest=7'h21;
    seq.command.p_read_limit=1;
    seq.command.p_query=1;
    seq.start(agent.sequencer);
  endtask
  function automatic bit decode_limit(i3c_transfer item,output logic [15:0] length,
      output logic [7:0] ibi_length,output bit has_ibi);
    return item.get_length_word(length,ibi_length,has_ibi);
  endfunction

~~~


Runtime qualification remains NOT_RUN.
