# Arbitrated I3C SDR register transfers

Call register_sdr or run i3c_register_sdr_seq. Use command.p_ followed by each task argument name. Supply the dynamic destination, direction, byte offset, one to four pointer bytes, byte order, outgoing bytes and read count. Pointer arithmetic must fit the configured width. The application must also respect device capacity.

The controller first arbitrates the broadcast header. A competing event is handled using the same masks, payload limit, attempt count and shared deadline as [arbitrated SDR](arbitration.md). Only a winning controller sends the private write header and pointer, including odd parity for each byte. Writes append payload in that segment. Reads use repeated START and the private read header without releasing ownership. The original arbitrated_sdr API retains its pointer-free behavior.

## Results

pointer_sent counts pointer bytes transmitted with parity. transferred excludes pointer bytes. A read address NACK can follow a successful pointer write. Never assume that failure rolls back the target pointer. An early target T-bit termination can complete with fewer bytes than read_count. Inspect transferred and incoming before using the result. The event queues preserve headers, flattened data, lengths, event codes and arbitration loss positions.

Status 0 indicates link completion, 1 invalid arguments, 2 header NACK, 3 timeout, 5 unknown samples, 6 reset and 7 arbitration attempts exhausted. An SDR write has no per-byte acknowledgement. Device-specific write acceptance requires application feedback. See [shared SDR and HDR-DDR registers](shared_registers.md).

## Interface example

```systemverilog
  import i3c_vip_pkg::*;
  task automatic register_example(virtual i3c_if bus);
    i3c_register_sdr_seq seq;
    logic [7:0] tx[$],rx[$],headers[$],events[$];
    int unsigned lengths[$],codes[$],losses[$],sent,count,status;
    seq=new();
    bus.register_sdr(7'h31,1,16'h1200,2,0,tx,4,
                     '0,'0,0,0,3,4096,rx,headers,events,
                     lengths,codes,losses,sent,count,status);
  endtask
```

Size the UVM driver watchdog for the entire operation. Runtime qualification remains NOT_RUN.

## Mixed SDR message lists

See [Schedule pointer and direct I3C SDR messages with one deadline](sdr_train.md). Runtime qualification remains NOT_RUN.

## SDR target NACK continuation

See [Continue I3C SDR lists after a private address NACK](sdr_nack.md). Runtime qualification remains NOT_RUN.
