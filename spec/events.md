# Queued IBI and Hot-Join requests

Use queue_event on i3c_responder_if or the UVM responder while serve owns the pins. It serializes ordinary target responses and target-initiated events. The raw send_ibi, hot_join and request_ibi tasks require exclusive ownership. Connect resolved SDA with a pull-up and provide a running reference clock.

## Example

Call after dynamic address assignment. Supply an IBI-capable target configured to send data. The first byte is the mandatory data byte. The controller requests termination at the second byte. The example uses a shared controller and target only to illustrate API calls.

~~~systemverilog
  import i3c_vip_pkg::*;
  task automatic receive_one(i3c_agent agent,virtual i3c_responder_if peer);
    i3c_receive_event_seq s=new();
    byte unsigned data_q[$]='{8'ha1,8'h42,8'h55};
    s.command.p_allowed[peer.dynamic_addr]=1;
    s.command.p_with_data[peer.dynamic_addr]=1;
    s.command.p_allow_join=1; s.command.p_max_bytes=2; s.command.p_budget=512;
    if(!peer.queue_event(0,data_q,2)) $fatal(1,"IBI queue");
    s.start(agent.sequencer);
    $display("status %0d header %h bytes %p",s.command.status,
             s.command.p_header,s.command.p_payload);
  endtask
~~~

## Target

queue_event(hot,payload,retries) copies the payload. Set hot for a Hot-Join request from an unassigned target with no payload. Clear it for an assigned target's IBI. Empty IBI payloads require the controller to expect a header-only event. The call rejects mismatched assignment state. Queued events that become incompatible after an address change are discarded. Reset clears the queue.

Set free_ticks to the required number of consecutive idle reference samples. The default is three. For simultaneous contenders use a common reference clock and queue before the same free interval. Contenders start one simulation precision step after the reference edge. Only targets that lose header arbitration or receive NACK retry, up to retries additional attempts. Use distinct assigned addresses. Multiple unassigned targets can share a Hot-Join header. After acceptance, schedule daa_discover with a legal address pool and the current occupied bitmap.

Set event_budget to bound an attempt in reference clocks after the target claims SDA. Zero disables this timeout. On timeout the target releases SDA, discards the attempt and reports code 5. Recover the bus or reset before further traffic if the controller stopped mid-frame. No timeout is applied while waiting for a free bus.

Notices on requests have meta[31] set and the event header in meta[7:0]. id counts attempts from one. count and data describe transmitted bytes. Codes 0, 2, 3, 4 and 5 mean accepted, NACK, arbitration loss, early termination and target timeout. The counters accepted_events, event_nacks, arbitration_losses and event_timeouts reset with the target.

## Controller

Use receive_event or i3c_receive_event_seq. Set allowed and with_data independently by dynamic address. Match the target's actual payload capability. allow_join controls header 04h separately. The controller NACKs disallowed addresses and payload-bearing requests with zero receive capacity. It pulls SDA low during a continuing T-bit when the byte limit is reached, then issues STOP. See the [MIPI I3C FAQ on read termination](https://www.mipi.org/hubfs/I3C-Resources/MIPI-I3C-v1-2-FAQs-public-edition.pdf#page=122).

budget bounds the complete event including waiting for START. Set the outer driver watchdog higher. Status 0 means complete, 1 invalid budget, 2 rejected header, 3 timeout, 4 early termination, 5 unknown sample and 6 direct interface reset. Preserve the returned payload prefix on status 4. Each call receives one event. Schedule further calls for retries or other contenders.

The service expects an event receive window. Use arbitrated_sdr to handle a target START while issuing a private SDR command. Functional qualification is pending.

## Controller arbitration

See [private SDR transfers with pending IBI or Hot-Join](arbitration.md).

## Incremental discovery

See [Hot-Join and discovery](join_discovery.md) for event arbitration, bounded assignment and partial reservations.

## Target event control

See [Control queued I3C interrupt and Hot Join events with ENEC and DISEC](event_control.md). Runtime qualification remains NOT_RUN.

## GETSTATUS Format 1

See [Implement direct I3C GETSTATUS Format 1 on controller and target](get_status.md). Runtime qualification remains NOT_RUN.

## I3C transfer length CCCs

See [Implement I3C read write and IBI length controls](length_cccs.md). Runtime qualification remains NOT_RUN.
