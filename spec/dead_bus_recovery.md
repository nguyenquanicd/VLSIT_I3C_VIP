# I3C Dead Bus Recovery

Use `recover_dead_bus` on the controller interface of a device configured for shared controller pins and currently acting as a Target. The task implements the optional [I3C Basic v1.2 DBR procedure](https://www.unibog.com/pdfs/resources/MIPI-I3C-Basic-Specification-v1-2-public-edition.pdf#page=167). Connect the resolved pins and controller driver enables as shown in [Shared controller pins](shared_handoff.md).

- With `observe_target_start=1`, arm the task before an IBI or CRR START request. A falling SDA edge while SCL is high starts the recovery timer. `start_window` bounds the wait for a request. This path lets the Target's regular IBI or CRR service complete when the active controller responds.
- With `observe_target_start=0`, the controller-capable endpoint uses its SDA driver to request START on an idle bus. SCL remains disconnected. If the existing controller clocks the request, the probe releases SDA and returns `DBR_CLOCKED`.
- After the default 50 ms without an SCL response, the candidate checks that SCL remains high and SDA remains low. It completes START by pulling SCL low, then runs the initial arbitration header and completes the transfer before returning `DBR_TAKEN`. Use `takeover_delay` to stagger multiple concurrent candidates in a shared simulation. A later candidate that observes SCL activity during this delay returns `DBR_LOST` and stays in Target mode. A candidate that cannot resolve SCL low after enabling its driver returns `DBR_BUS_INVALID`.
- Pass the prior DEFTGTS and DEFGRPA topology when available. A successful recovery clears cached bus settings and imports the group inventory if the topology is complete. `roster_adopted` reports the result. After takeover, use the ordinary controller services for status reads or ENTDAA.

To model an inactive former controller, call `suspend_controller_for_dbr` at an idle bus boundary. It releases both drivers and the modeled controller pull-up. `resume_controller_after_dbr` returns false after it has observed bus activity and leaves that interface in Target mode. Use the bench's resolved idle bias while neither controller drives the pins.

`tcas_max` defaults to the standard 50 ms threshold. An explicit smaller value supports accelerated scenarios. Reset cancels a pending attempt and restores the shared-controller reset configuration.

For passive capture, set `i3c_cfg.observe_dead_bus`. The monitor reports a candidate when it sees SCL fall after the SDA request has been held low with SCL high for at least `dead_bus_threshold`, which defaults to 50 ms. The item carries `dead_bus_candidate` and `dead_bus_wait_ns`. The pins establish timing but do not identify which device took the controller role.

Runtime qualification is deferred.
