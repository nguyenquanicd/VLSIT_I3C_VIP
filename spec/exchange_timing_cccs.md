# I3C exchange timing commands in SDR and HDR-BT

Set timing_control_enable on the target for the Timing Control command profile. Configure timing_frequency and timing_inaccuracy using the GETXTIME byte encodings. SETXTIME supports DFh to enable Basic Async Mode 0 and FFh to exit. Both commands clear the sampled overflow state. GETXTIME returns the supported modes, current state, frequency and inaccuracy in that order. The application can set timing_counter_overflow when modeling an external timestamp source. A successful read clears it.

Use set_exchange_timing and get_exchange_timing on SDR. For HDR-BT, use hdr_bt_ccc with SETXTIME_BCAST, SETXTIME_DIRECT or GETXTIME. Pass the SETXTIME subcommand as its final argument. In HDR-BT, a broadcast subcommand goes into Cmd2 of the Indicator, and a directed subcommand goes into Cmd0 of the Selector. Both writes have no data blocks. GETXTIME returns four logical data bytes. Use individual assigned targets for directed requests.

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

The passive get_timing_information helper decodes completed SDR or HDR-BT GETXTIME responses. Use the observed HDR-BT header bytes to inspect SETXTIME subcommands. The profile models timing configuration and readback. Mode 0 IBI timestamp generation and interpolation remain open.

See [MIPI SETXTIME subcommands](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=383), [GETXTIME fields](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=384) and [HDR-BT CCC header layouts](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=336).

Runtime qualification remains NOT_RUN.
