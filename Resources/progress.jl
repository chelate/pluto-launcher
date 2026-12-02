module RunProgress
import Pluto
using UUIDs

Base.@kwdef mutable struct Run
    active::Bool = false
    cells::Set{UUID} = Set{UUID}()
    timestamps::Dict{UUID,Float64} = Dict{UUID,Float64}()
end
const runs = Dict{UUID,Run}()

# Consume Pluto's state-change events as well as snapshots: polling alone misses
# short cells and entire reactive runs that finish between two UI refreshes.
function observe(nb; finished=false)
    run = get!(Run, runs, nb.notebook_id)
    present = Set(c.cell_id for c in nb.cells)
    intersect!(run.cells, present)
    filter!(pair -> pair.first in present, run.timestamps)
    busy = Set(c.cell_id for c in nb.cells if c.running || c.queued)
    changed = Set(c.cell_id for c in nb.cells if c.output.last_run_timestamp > get(run.timestamps, c.cell_id, 0.0))
    if !isempty(busy) || !isempty(changed)
        if !run.active
            empty!(run.cells)
            run.active = true
        end
        union!(run.cells, busy, changed)
    end
    for c in nb.cells
        run.timestamps[c.cell_id] = c.output.last_run_timestamp
    end
    finished && (run.active = false)
    run
end

function status(nb)
    run = observe(nb)
    busy = any(c -> c.running || c.queued, nb.cells)
    # Do not count a previous error while that cell is waiting to be re-evaluated.
    errors = count(c -> c.errored && !c.running && !c.queued, nb.cells)
    suffix = errors == 0 ? "" : " · $errors " * (errors == 1 ? "error" : "errors")
    if busy && !isempty(run.cells)
        total = length(run.cells)
        completed = count(c -> c.cell_id in run.cells && !c.running && !c.queued, nb.cells)
        return "Running · $completed/$total" * suffix
    end
    titlecase(replace(nb.process_status, "_" => " ")) * suffix
end

function event(event)
    if event isa Pluto.StateChangeEvent
        observe(event.notebook)
    elseif event isa Pluto.NotebookExecutionDoneEvent
        observe(event.notebook; finished=true)
    elseif event isa Pluto.ShutdownNotebookEvent
        delete!(runs, event.notebook.notebook_id)
    end
end
end
