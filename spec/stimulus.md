# I3C stimulus and coverage

The private operations use SDR. The RSTDAA variant sends broadcast command 06h. Choose a legal assigned address for the selected bus.

The active agent supplies cfg to its sequencer. Use the block sequence for combinations or a named variant for a fixed constraint. The sequence randomizes at start if the caller has not randomized it. Each start consumes one configuration. Read last_item after completion. A window holds the sequencer until all slots complete or the watchdog aborts it. Set max_cycles for the entire request. Span counts decoded words.

The opt-in i3c_error_seq drives UNKNOWN_DATA for one sample and restores idle. Its exp_chk_id names i3c_chk_pkg::CHECK_ID. Use a four-state simulator for X injection. A peer can accept an invalid transfer or remain stalled. Isolate negative traffic and reset the peer before resuming normal operation. An expected ID does not suppress or confirm the assertion.

## Sequence classes

- i3c_block_seq
- i3c_private_read_seq
- i3c_private_write_seq
- i3c_rstdaa_seq
- i3c_error_seq

## Example inside a UVM task

```systemverilog
i3c_block_seq s = new();
if (!s.randomize() with { count == 1; }) $fatal;
s.start(agent.sequencer);
```

## Coverage

With en_cov enabled the monitor supplies the subscriber independently of external listeners. COV-I3C-OUTCOME samples malformed and reset-aborted records. COV-I3C-MODES excludes those records and crosses read_en with span and each remaining field individually.

Observed fields include read_en, restarted, header_ack, hdr, terminated, rejected, has_crc. These are coverage definitions. No coverage percentage or compliance result is available.

## Source files

- [hdl/i3c_checker.sv](../hdl/i3c_checker.sv)
- [uvm/i3c_agent.svh](../uvm/i3c_agent.svh)
- [uvm/i3c_coverage.svh](../uvm/i3c_coverage.svh)
- [uvm/i3c_driver.svh](../uvm/i3c_driver.svh)
- [uvm/i3c_item.svh](../uvm/i3c_item.svh)
- [uvm/i3c_monitor.svh](../uvm/i3c_monitor.svh)
- [uvm/i3c_vip_pkg.sv](../uvm/i3c_vip_pkg.sv)
- [uvm/seq/i3c_library.svh](../uvm/seq/i3c_library.svh)


## Sequenced operations

See [multi-step UVM operations](services.md) for command fields and an example.
