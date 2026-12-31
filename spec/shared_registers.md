# Shared SDR and HDR-DDR register target

Call configure_registers before serve(). Leave it uncalled to retain queued private replies. Connect a controller to the resolved bus. Complete dynamic address assignment or preload the assignment as below.

```systemverilog
  logic clk,rst_n,scl,sda_out,sda_oe;
  tri1 sda;
  assign sda=sda_oe?sda_out:1'bz;
  i3c_responder_if peer(clk,rst_n,scl,sda,sda_out,sda_oe);
  initial begin
    peer.assigned=1;
    peer.dynamic_addr=7'h31;
    peer.enable_hdr=1;
    peer.configure_registers(2,65536,32);
    peer.map_hdr_window(7'h23,16'h1200,8);
    peer.registers[16'h1200]=8'hca;
    peer.registers[16'h1201]=8'hfe;
    peer.serve();
  end
```

## Private SDR access

configure_registers takes pointer width in bytes (1 through 4), capacity in bytes, maximum read length (1 through 65535) and an optional least-significant-byte-first flag. The default pointer order is most significant byte first. Read misses return register_fill, initially zero.

A private write containing 12h and 00h sets the example pointer to 1200h. A repeated START read then returns CAh and FEh as its first two bytes. Each transferred byte advances the pointer even if the controller ends the read before the configured maximum. Code 4 identifies early termination. Reads and writes wrap at capacity.

A write may append payload after the pointer. The target applies the entire segment at STOP or repeated START only after validating its parity, pointer and access rights. An empty write leaves the pointer unchanged. Set register_read_only to permit pointer changes while rejecting payload writes. Code 8 reports local bounds, format or protection errors. SDR does not add a per-byte ACK for this policy.

## HDR-DDR access

Enable HDR and call map_hdr_window with a seven-bit command, base byte address, word count (1 through 65535), optional little_endian and read_only flags. The direction bit selects a read or write on the same window. In the example A3h reads eight words starting with CAFEh. Opcode 23h writes up to eight words. After a successful write of 1234h, private SDR reads at 1200h and 1201h return 12h and 34h. Little-endian mode swaps bytes within each word.

Mapped reads offer the configured number of words. Match fixed-length controller requests to the window size or use flow control for early termination. Commands always start at the window base and leave the SDR pointer unchanged. A rejected, oversized, interrupted or parity/CRC-failed write leaves the window unchanged. With write_ack enabled, protected writes can be rejected at the command preamble. Without write_ack, inspect the target observation for the local rejection.

## Ownership and reset

Mapped commands and private SDR reads bypass reply queues. Unmapped HDR commands and application-defined direct CCC reads retain the existing policy. Configure the target before starting traffic. Reassigning the dynamic address retains the byte store. Reset clears assignment and pointer, discards unfinished work and keeps committed bytes. register_reads and register_writes count transferred read bytes and committed write bytes. rejected_writes counts rejected segments at the storage update stage, excluding preamble NACKs.

These are application stimulus policies. Runtime qualification remains NOT_RUN.

## Controller pointer transfers

See [controller API and sequence](pointer_controller.md) for pointer byte order, write handling and repeated START reads.

## Mixed SDR message lists

See [Schedule pointer and direct I3C SDR messages with one deadline](sdr_train.md). Runtime qualification remains NOT_RUN.

## I3C transfer length CCCs

See [Implement I3C read write and IBI length controls](length_cccs.md). Runtime qualification remains NOT_RUN.
