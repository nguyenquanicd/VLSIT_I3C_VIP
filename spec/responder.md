# I3C responder

Dynamic address assignment participant, SDR private access, broadcast and direct CCC selection and IBI request.

## Connection

Compile sim/i3c_vip.f with UVM. Use i3c_responder_if on the peer side and connect external pins by name. clk is the reference clock and rst_n is asynchronous active low. The i3c_responder component in i3c_vip_pkg is a separate active component. Do not attach another active driver to its outputs. For non-default interface parameters, call serve directly from the testbench instead of using the default-width component.

~~~systemverilog
// In the build phase of an environment that owns a virtual interface named bus
uvm_config_db #(virtual i3c_responder_if)::set(this,"peer","vif",bus);
peer = i3c_vip_pkg::i3c_responder::type_id::create("peer",this);
~~~

Declare peer as i3c_vip_pkg::i3c_responder. The enclosing test owns phase objections. In UVM, subscribe to peer.observed. In direct mode, fork bus.serve() once and consume bus.requests directly. Do not use both consumers concurrently.

## Response policy

Use i3c_responder_pkg::packet for exchanges. The fields data, mask and side are 32-bit queues. Transfer ownership after posting. The default next_reply policy consumes a preloaded bus.replies entry or returns an empty zero-delay packet. Set blocking_reply only when a policy is ready to supply packets before their deadline. Missing data reads as zero. A reset cancels the in-flight task. Legacy queue contents persist by default. Set flush_on_reset to discard stale policy entries.

Set PID, BCR and DCR before ENTDAA. Broadcast RSTDAA clears the assigned flag. Direct CCC opcodes are forwarded in meta for application policy. Call request_ibi with service stopped for address arbitration and acknowledge only.

## Limits

Use settings and write ACK flags supported by the target. Broadcast affects all participating targets. The addressed target provides readback. See [extension API](extensions.md) for details. No qualification results.

## Companion API

Call assign_addresses with available addresses and inspect returned identities. ccc_write takes a command, destination and byte queue. hdr_ddr_edges expects already framed bits and returns raw samples.

Use standalone interface tasks only with the corresponding driver quiescent, reset released and an external timeout. Do not run a second service loop on the same pins.


## Extended profile

[HDR-DDR framing, CRC5, multi-lane transport, hot join and IBI payloads](extensions.md). The extended profile documents optional modes beyond the baseline above. Verification is deferred.


## Capability discovery, fixed-length HDR-DDR and lane mapping

See the [profile API and configuration](profiles.md). Runtime qualification is deferred.


## HDR-DDR preamble ownership and early termination

See the [advanced mode API and configuration](modes.md). Runtime qualification is deferred.


## ENDXFER configuration with bounded HDR-DDR flow control

See the [combined mode API](combinations.md). Runtime qualification is deferred.


## I3C target capability, ENDXFER and HDR-DDR responses

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.


## Command-specific read data

The 16-bit key packs HDR flag, eight-bit command or metadata and seven-bit target address, high to low. Private SDR reads use zero command when none is present. Built-in capability and ENDXFER replies have priority. A miss uses next_reply.

Call peer.post_key(key,response) or bus.post_key(key,response) before the selection point. Each key has its own FIFO. The call stores a packet copy. One matching selection consumes one entry. A keyed response does not create a reactive handshake. Configure blocking_reply only if the normal fallback packet can be provided in time.

### Reset and ownership

Each observation is a packet snapshot with a monotonically increasing ticket and the current reset epoch. The UVM post method copies its argument. Configure flush_on_reset before service to discard pending requests and queued responses at an asserted reset during service. This includes any keyed policies, AXI read replies, UART mirror or USB endpoint queues present in this interface. Configuration tables and mapped storage remain separate. The default retains queued traffic. Direct users can call discard_queued while service is quiescent. Runtime qualification remains deferred.


## Device discovery

[Handle multiple ENTDAA targets, directed address changes and identity reads](discovery.md).

## Target events

See [queued IBI, Hot-Join and early read termination](events.md).

## Controller arbitration

See [private SDR transfers with pending IBI or Hot-Join](arbitration.md).

## Shared register target

See [private SDR and mapped HDR-DDR registers](shared_registers.md) for cross-mode transfers, byte order and write protection.

## GETSTATUS Format 1

See [Implement direct I3C GETSTATUS Format 1 on controller and target](get_status.md). Runtime qualification remains NOT_RUN.

## RSTACT and Target Reset Pattern

See [Implement I3C RSTACT and Target Reset Pattern](target_reset.md). Runtime qualification remains NOT_RUN.

## Group addresses and multicast writes

See [Implement I3C group addressing and multicast writes](group_addressing.md). Runtime qualification remains NOT_RUN.
