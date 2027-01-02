# HDR-BT protocol blocks and lane packing

The i3c_hdr_bt_pkg exposes the I3C Basic v1.2 Header, Data and CRC block codec. Use bt_encode_header for a controller header and bt_encode_payload for its body. For multi-lane formats, pass the selected MLANE format byte. Coding 0 uses a one-lane header, Coding 3 uses a two-lane header and Coding 7 uses a four-lane header. Data and CRC blocks use the lanes selected for the addressed target or group. Each edge records a value and drive mask so the transmitter releases SDA0 for acknowledgement, termination or CRC verification at the appropriate half-clock. The dual-lane Data Transition_Control byte uses the v1.2 bit swap. Header and CRC transition bytes keep their own packing. See the [I3C Basic framing and lane packing specification](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=319) and the [MIPI transition-control clarification](https://www.mipi.org/hubfs/I3C-Resources/MIPI-I3C-v1-2-FAQs-public-edition.pdf#page=93).

Supply complete byte pairs. The encoder pads the physical last Data Block to 32 bytes and excludes its padding from the checksum. It omits Data and CRC blocks for an empty v1.2 transfer. Both checksum widths use the protocol byte order, and the decoder checks header parity, expected block boundaries and the final CRC. Capture the resolved SDA values during released half-clocks. Decoding distinguishes header NACK, bad CRC, and matching CRC without receiver verification. The receive codec recognizes allowed Data Block Delay bytes and receiver termination. The payload encoder produces uninterrupted blocks.

Use exchange_hdr_bt on the parameterized lane interface to emit an already packed edge stream while collecting resolved samples. Start it with SCL low and give it exclusive access to the selected pins. Join decoded block results to the separately tracked group membership when observing a group write. The controller and responder use the block codec for managed writes, including automatic mode entry, acknowledgment and exit. Managed reads also reuse the block codec. The chain service keeps the bus in HDR-BT across messages. See [HDR-BT CCC framing](hdr_bt_ccc.md) for command scheduling.

~~~systemverilog

  import i3c_topology_pkg::*;
  import i3c_hdr_bt_pkg::*;

  task automatic encode_group_write(input address_t group_address,input octet_t agreed_format,
                                    input bt_bytes_t data_bytes,output bt_edges_t header_edges,
                                    output bt_edges_t body_edges,output bt_status_t status);
    bt_header_t header;
    header='0;
    header.address=group_address;
    header.command=32'h01000020;
    header.crc32=1;
    status=bt_encode_header(header,agreed_format,1,header_edges);
    if(status==BT_OK) status=bt_encode_payload(header,agreed_format,data_bytes,body_edges);
  endtask

  function automatic bt_status_t decode_group_body(input bt_header_t decoded_header,
       input octet_t agreed_format,input bt_samples_t captured_body,output bt_bytes_t data_bytes);
    bit terminated;
    int unsigned delay_count;
    return bt_decode_payload(decoded_header,agreed_format,captured_body,data_bytes,terminated,delay_count);
  endfunction

~~~


Runtime qualification remains NOT_RUN.

## Managed HDR-BT writes

See [Drive I3C HDR-BT writes from mode entry through target CRC acknowledgement](hdr_bt_write.md). Runtime qualification remains NOT_RUN.

## Managed HDR-BT reads

See [Read I3C HDR-BT payloads with controller clocks and CRC verification](hdr_bt_read.md). Runtime qualification remains NOT_RUN.

## HDR-BT restart chains

See [Chain I3C HDR-BT reads and writes through HDR Restart](hdr_bt_chain.md). Runtime qualification remains NOT_RUN.

## HDR-BT target-driven SCL

See [HDR-BT reads with target-driven SCL](hdr_bt_target_clock.md). Runtime qualification remains NOT_RUN.
