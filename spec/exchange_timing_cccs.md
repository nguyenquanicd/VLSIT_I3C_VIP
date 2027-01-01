# I3C exchange timing commands in SDR and HDR-BT

Set timing_control_enable on the target for the Timing Control command profile. Configure timing_frequency and timing_inaccuracy using the GETXTIME byte encodings. SETXTIME supports DFh to enable Basic Async Mode 0 and FFh to exit. GETXTIME returns the supported modes, current state, frequency and inaccuracy in that order. The application can set timing_counter_overflow when modeling an external timestamp source. A successful read clears it.

Use set_exchange_timing and get_exchange_timing on SDR. For HDR-BT, use hdr_bt_ccc with SETXTIME_BCAST, SETXTIME_DIRECT or GETXTIME. Pass the SETXTIME subcommand as its final argument. In HDR-BT, a broadcast subcommand goes into Cmd2 of the Indicator, and a directed subcommand goes into Cmd0 of the Selector. Both writes have no data blocks. GETXTIME returns four logical data bytes and uses an individual dynamic address.

## Discover timing support

The Target advertises Timing Control in GETCAP3 bit 7 when enabled. Use `discover_exchange_timing(address,profile,status)` to query the controller-visible oscillator frequency, inaccuracy, Mode 0 support and state, and the overflow indication. The helper checks GETCAPS first. On a Target that reports I3C Basic v1.2 or later, status 8 indicates it did not advertise Timing Control. Older Targets and Targets that NACK GETCAPS are probed with GETXTIME. A successful GETXTIME query clears the overflow bit in the Target.

The passive `get_exchange_timing_profile` accessor decodes the same fields from a completed SDR or HDR-BT GETXTIME reply.

## Configure a Group Address

Pass a known Group Address to `set_exchange_timing` in SDR or to `hdr_bt_ccc` with opcode `SETXTIME_DIRECT`. Before sending the multicast, the controller queries each recorded member's Timing Control support and checks Mode 0 support when selecting Mode 0. This preflight reads GETXTIME on supporting members and clears their reported overflow bits. If a member fails the preflight, SDR returns `ack=0` and HDR-BT reports `BT_CAPABILITY`. For HDR-BT, use the negotiated common group format. The Group Address shares an ACK slot, so use each member's individual GETXTIME to confirm the applied state.

```systemverilog
import i3c_topology_pkg::*;
import i3c_hdr_bt_pkg::*;

task automatic enable_timing(virtual i3c_if host,input address_t address,input octet_t format,
                             output bt_message_results_t results,output bt_status_t status);
  bt_ccc_endpoints_t endpoints;
  endpoints.push_back('{address,format,16'd0});
  host.hdr_bt_ccc(SETXTIME_DIRECT,format,endpoints,{},30000,40ns,
                  results,status,{},'0,0,TIMING_MODE0);
endtask
```

The passive get_timing_information helper decodes completed SDR or HDR-BT GETXTIME responses. Use the observed HDR-BT header bytes to inspect SETXTIME subcommands. Use [Mode 0 IBI timestamps](mode0_ibi.md) for event counters and Controller time reconstruction.

See [MIPI SETXTIME subcommands](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=383), [GETXTIME fields](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=384), [GETCAP3 advertisement](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=219) and [Group Address CCC use](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=162).

Runtime qualification remains NOT_RUN.
