# USB periodic split planning

Use plan_splits to check a finite high-speed hub calendar without driving the bus. It shares the same descriptor priority, fragment sizing, completion spacing and placement function with split_calendar. Existing callers of split_calendar retain best-effort scheduling and per-route missed accounting.

Supply one movable bit per route, a horizon of 1 to 65536 frames, an absolute first_frame and a search_limit in candidate phase assignments. Set the limit to zero for exhaustive phase search. Cost can grow exponentially. The planner tries each preferred phase first and wraps in increasing order, undoing earlier placements if a later route cannot fit. A zero movable bit pins the supplied phase. Each movable period must fit the horizon so an endpoint cannot disappear by moving outside the window. A fixed route may be absent if its next occurrence is beyond the horizon.

ISO OUT reserves one slot per 188 bytes including one for an empty packet. All its fragments fit within the first six microframes. Other chains reserve the start, a gap and every requested completion opportunity. Chains may cross a frame boundary but must end inside the window. Each microframe is exclusive even during the gap. An idle microframe still carries SOF.

| Status | Result |
|---|---|
| 0 | All due chains fit. Only phase fields change. slot_owner and slot_step contain eight records per frame |
| 1 | Invalid descriptor, flags or horizon |
| 3 | No phase assignment fits under the scheduler's descriptor order and earliest-start policy |
| 4 | Search limit reached. Feasibility remains unknown |

On failure both slot queues are empty and all descriptors retain their input state. visited counts candidates including pinned choices. The owner is the zero-based descriptor index and the step is the offset from its start. Both are minus one for free slots. Use the exact output entries in the same order and window for execution. Replan after changing an OUT payload length, retry budget or horizon. Inspect live status and missed counters separately. The plan cannot predict downstream responses, timeouts or actual link timing.

## Example

Two ISO OUT endpoints with 940 bytes each, period 2 and phase 0 need five microframes each. Set the first movable bit to zero and the second to one. Over two frames beginning at frame zero, the second route can move to phase 1. With both phases locked the same requests cannot fit.

~~~systemverilog
  import usb20_vip_pkg::*;
  task automatic reserve(usb20_agent agent, usb20_service_types::reservation_t routes[$],
                         bit movable[$], int unsigned ticks);
    usb20_plan_splits_seq plan=new();
    usb20_split_calendar_seq run_cal=new();
    plan.command.p_entries=routes;
    plan.command.p_movable=movable;
    plan.command.p_frames=16;
    plan.command.p_first_frame=0;
    plan.command.p_search_limit=4096;
    plan.start(agent.sequencer);
    if(plan.command.p_status!=0) return;
    run_cal.command.p_entries=plan.command.p_entries;
    run_cal.command.p_frames=plan.command.p_frames;
    run_cal.command.p_first_frame=plan.command.p_first_frame;
    run_cal.command.p_slot_ticks=ticks;
    run_cal.start(agent.sequencer);
    if(run_cal.command.p_status!=0) $error("Calendar execution failed");
  endtask
~~~

Runtime qualification remains deferred.

## Hub and direct calendar

See [Schedule hub splits and direct USB transfers on a shared microframe clock](hub_calendar.md). Runtime qualification remains NOT_RUN.
