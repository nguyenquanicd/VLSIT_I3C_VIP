# Prepare an I3C secondary controller for handoff

Arm the successor with await_controller_role. Call prepare_and_handoff_controller_role on the active interface with exclusive access to the bus. It reads GETSTATUS Format 1 and stops if the device reports that it cannot participate. It checks the base GETCAPS and GETMXDS responses before using their optional CRCAPS and CRHDLY selectors. The optional directed reads retry the addressed header once on NACK. The returned handoff profile indicates which responses were obtained. See the [I3C Basic v1.2 handoff preparation procedure](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=362).

When CRHDLY requests a different activity state, the active controller sends broadcast ENTAS0 through ENTAS3. The selected state determines both CE3 wait windows, with a minimum of 100 us. State 2 extends each window to 2 ms and state 3 to 50 ms. The responder exposes broadcast and accepted directed ENTAS updates as bus_activity_hint. See the [GETMXDS CRHDLY response format](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=143).

## Target wake latency after ENTAS

Before starting the responder, call `configure_activity_wakeup(state1, state2, state3)` with time values to enable early-address NACK behavior. For example, pass `(20us, 400us, 5ms)`. Each nonzero latency opts into sleeping for that state. The respective limits are 100 µs, 2 ms and 50 ms. Zero keeps the Target ready for that state, and all three values default to zero. ENTAS0 selects immediate readiness.

A valid broadcast or directed ENTAS sets the activity hint. For a configured state, the Target expects to become ready by the activity interval's end. A new SDR START begins waking the Target early and can shorten the wait to the configured latency from that START. The Target leaves an otherwise eligible address unacknowledged if the ACK slot arrives before that deadline. A later retry can be accepted once the Target wakes. Early wake starts on bus activity even when the address is for another Target. The original ENTAS train can address multiple Targets using repeated STARTs; this responder retains the directed command across other Targets' segments. An SDR directed ENTAS to an assigned Group Address applies the hint to each member that accepts the CCC. A valid HDR-BT ENTAS sets the same hint for the next SDR START.

Read `activity_nacks` for the count of address ACKs suppressed by this model. Other Targets can still ACK a broadcast on the shared bus. Pin reset or a nonzero Target Reset action clears the pending delay, hint and counter. This policy governs incoming SDR headers; existing Target-initiated event scheduling and in-mode HDR handling use their own timing.

[MIPI I3C Basic v1.2, Activity States](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=75) · [Directed and broadcast ENTAS formats](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=113) · [Group addressing](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=162)

## Controller readiness and example

When CRCAPS advertises deep sleep or processing delay, the active controller polls PRECR. A stale roster triggers a fresh DEFTGTS and the required DEFGRPA messages from the supplied device and group lists. Further polls use the requested interval until the responder is ready or the attempt count is exhausted. GETACCCR follows only after readiness. Use mark_role_deep_sleep on a responder configured to advertise deep sleep to model a missed roster. Use role_topology_processing to model the delay after a valid announcement. The responder rejects offers while stale or processing. See the [GETSTATUS PRECR format](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=131).

Status 11 reports a broadcast NACK in preparation, 12 reports that the secondary cannot participate, and 13 reports missing resynchronization data or readiness polling exhaustion. The shared-pin handoff service supplies the other status codes. With address tracking enabled, the passive monitor reports the defining byte and get_handoff_preparation extracts a correctly terminated reply.

Configure event policy and line modes before calling this service. For automatic role pass-back, arm the borrower before capability discovery. Supply the current roster and group definitions for [Multi-Lane handoff preparation](handoff_lanes.md).

~~~systemverilog

  import i3c_topology_pkg::*;
  import i3c_vip_pkg::*;

  function automatic void configure_readiness(virtual i3c_responder_if target);
    target.role_ready=1;
    target.role_precr_enable=1;
    target.role_delay_enable=1;
    target.role_capabilities_enable=1;
    target.role_capabilities_byte2=1;
    target.role_caps1=8'h02;
    target.role_caps2=8'h0c;
    target.role_topology_processing=20us;
    target.role_activity_state=2;
  endfunction

  task automatic pass_role(virtual i3c_if current,input address_t next_address,
                           input device_list_t devices,input group_list_t groups,
                           output int unsigned status);
    handoff_profile_t profile;
    logic [7:0] reply;
    current.prepare_and_handoff_controller_role(next_address,devices,groups,6,10us,
                                                 2048,100ns,profile,reply,status);
  endtask

  function automatic bit inspect_handoff_query(i3c_transfer item,
                                                output logic [15:0] word,
                                                output int unsigned count);
    return item.get_handoff_preparation(word,count);
  endfunction

~~~


Runtime qualification remains NOT_RUN.

## Automatic controller pass-back

See [Return borrowed I3C controller role to the prior owner](controller_pass_back.md). Runtime qualification remains NOT_RUN.

## HDR-BT target information queries

See [HDR-BT target information queries](hdr_bt_queries.md). Runtime qualification remains NOT_RUN.
