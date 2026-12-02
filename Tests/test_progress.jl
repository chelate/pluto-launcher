import Pluto
using Test
include(joinpath(@__DIR__, "..", "Resources", "progress.jl"))
const observations = String[]
session = Pluto.ServerSession(; options=Pluto.Configuration.from_flat_kwargs(
    launch_browser=false,
    on_event=e->begin
        RunProgress.event(e)
        if e isa Pluto.StateChangeEvent || e isa Pluto.NotebookExecutionDoneEvent
            push!(observations, RunProgress.status(e.notebook))
        end
    end,
))
nb = Pluto.Notebook([
    Pluto.Cell("a = (sleep(1); 1)"),
    Pluto.Cell("b = (sleep(1); a + 1)"),
    Pluto.Cell("c = (sleep(1); b + 1)"),
    Pluto.Cell("independent = (sleep(1); 42)"),
])
nb.path = joinpath(mktempdir(), "progress.jl")
session.notebooks[nb.notebook_id] = nb
function run(cells)
    empty!(observations)
    Pluto.update_run!(session, nb, cells; run_async=false)
    [s for (i,s) in enumerate(observations) if i == 1 || s != observations[i-1]]
end
try
    initial = run(nb.cells)
    @show initial
    @test any(==("Running · 0/4"), initial)
    @test any(==("Running · 1/4"), initial)
    @test any(==("Running · 3/4"), initial)
    @test last(initial) == "Ready"
    nb.cells[2].code = "b = (sleep(1); a + 10)"
    partial = run([nb.cells[2]])
    @show partial
    @test "Running · 0/2" in partial
    @test "Running · 1/2" in partial
    @test !any(s->occursin("/4",s), partial)
    @test last(partial) == "Ready"
    nb.cells[2].code = "b = (sleep(1); error(\"test error\"))"
    failed = run([nb.cells[2]])
    @show failed
    @test any(s->occursin("error",s), failed)
    @test startswith(last(failed), "Ready · ")
    @test count(c->c.errored, nb.cells) == 2
    nb.cells[2].code = "b = a + 1"
    nb.cells[3].code = "c = b + 1"
    fast = run([nb.cells[2],nb.cells[3]])
    @show fast
    @test last(fast) == "Ready"
    @test length(RunProgress.runs[nb.notebook_id].cells) == 2
    # An unrelated single-cell run must not inherit the preceding denominator.
    nb.cells[4].code = "independent = (sleep(1); 43)"
    single = run([nb.cells[4]])
    @show single
    @test "Running · 0/1" in single
    @test last(single) == "Ready"
    println("PASS: full run, reactive subset, completed counts, errors, fast runs, and Ready")
finally
    Pluto.SessionActions.shutdown(session, nb)
end
