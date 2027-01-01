# HDR-BT read and write chains

Call hdr_bt_chain with a queue of bt_message_t entries. Each entry specifies a Header, a negotiated format, and either the write data or the read budget. The controller checks every entry and queries peer capabilities while still in SDR. All entries must use the same HDR-BT coding. Their lane counts can differ where that coding and the addressed peer support it. Use dynamic addresses for reads and dynamic or assigned group addresses for writes.

The controller sends ENTHDR3 once, then sends an HDR Restart Pattern between messages and one HDR Exit followed by STOP. The Restart Pattern places four transitions on SDA0 while SCL is low and finishes with a validating SCL pulse. The receiver resumes header sampling after that pulse falls. Use a pattern hold of at least 32 ns in this digital profile. See the [MIPI I3C Basic HDR Restart definition](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=236) and the [HDR-BT framing figures](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=316).

The result queue contains the completed prefix in submission order, with a status, read bytes, and write-byte count per message. NACK, verified early termination and a read limit allow the next message to proceed. If all messages are processed, the chain returns the first of those results or BT_OK. A framing error, invalid checksum or unverified CRC ends the chain and its status takes precedence. Timeout and reset interrupt the chain. On a timeout during a message the result queue retains the earlier completed entries.

The same chain engine serves the single-message hdr_bt_read and hdr_bt_write APIs. The target emits its packet once per accepted message at the following Restart or Exit boundary. This service supports generic HDR-BT traffic with SCL ownership selected per read. See the HDR-BT CCC service for the supported command subset.

~~~systemverilog

  import i3c_hdr_bt_pkg::*;

  task automatic write_then_read(virtual i3c_if host,
                                 output bt_message_results_t results,output bt_status_t status);
    bt_messages_t messages;
    bt_message_t request;
    request.header='0;
    request.header.address=7'h10;
    request.header.command=32'h01000020;
    request.format=8'h01;
    request.write_bytes='{8'h11,8'h22};
    messages.push_back(request);

    request.header.read_en=1;
    request.header.command=32'h02000020;
    request.header.disallow_delay=1;
    request.write_bytes.delete();
    request.max_read_bytes=32;
    messages.push_back(request);
    host.hdr_bt_chain(messages,40000,40ns,results,status);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## HDR-BT target-driven SCL

See [HDR-BT reads with target-driven SCL](hdr_bt_target_clock.md). Runtime qualification remains NOT_RUN.

## HDR-BT Common Command Codes

See [HDR-BT Common Command Codes](hdr_bt_ccc.md). Runtime qualification remains NOT_RUN.
