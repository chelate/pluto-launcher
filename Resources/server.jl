import Pluto
using Base64, UUIDs
include(joinpath(@__DIR__, "progress.jl"))
include(joinpath(@__DIR__, "appearance.jl"))
const address = Ref("")
const actions = Dict{UUID,String}()
const output_lock = ReentrantLock()
function emit(kind, value="")
    lock(output_lock) do
        println(stdout, "PLUTO_", kind, "=", value)
        flush(stdout)
    end
end
session = Pluto.ServerSession(; options=Pluto.Configuration.from_flat_kwargs(
    host="127.0.0.1", launch_browser=false, auto_reload_from_file=true,
    injected_javascript_data_url="data:text/javascript;base64," * base64encode(read(joinpath(@__DIR__, "appearance.js"), String)),
    on_event = event -> begin
        RunProgress.event(event)
        if event isa Pluto.ServerStartEvent
            # Match the bound loopback address. Pluto's localhost-only external
            # availability check can display unrelated messages from that service.
            address[] = string(Pluto.HTTP.URI(event.address; host="127.0.0.1"))
            emit("READY", address[])
        end
    end,
))
function notebook_url(nb)
    uri = Pluto.HTTP.URI(address[])
    string(Pluto.HTTP.URI(uri; path="/edit", query=Dict("id"=>string(nb.notebook_id), "secret"=>session.secret)))
end
# Read only an already-created worker. Never create one or wait for initialization.
function worker_pid(notebook)
    task = get(Pluto.WorkspaceManager.active_workspaces, notebook.notebook_id, nothing)
    (task === nothing || !istaskdone(task) || istaskfailed(task)) && return ""
    workspace = fetch(task)
    worker = workspace.worker
    if !workspace.discarded && worker isa Pluto.WorkspaceManager.Malt.Worker &&
       Pluto.WorkspaceManager.Malt.isrunning(worker)
        return string(worker.proc_pid)
    end
    ""
end

function snapshot()
    rows = String[]
    for nb in sort(collect(values(session.notebooks)); by=n->n.path)
        state = get(actions, nb.notebook_id, RunProgress.status(nb))
        push!(rows, join([string(nb.notebook_id), base64encode(nb.path), base64encode(notebook_url(nb)), state, worker_pid(nb)], '\t'))
    end
    emit("STATE", base64encode(join(rows, '\n')))
end
# Reuse a loaded notebook by canonical path; a second open must not spawn a worker.
function open_notebook(path)
    header = open(path) do file
        readline(file)
    end
    header == "### A Pluto.jl notebook ###" || error("Not a Pluto notebook: " * path)
    canonical = realpath(path)
    for notebook in values(session.notebooks)
        if isfile(notebook.path) && realpath(notebook.path) == canonical
            return notebook
        end
    end
    Pluto.SessionActions.open(session, path)
end

# Graceful shutdown first; release an unresponsive worker after a short grace period.
function stop_notebook(notebook)
    workspace = Pluto.WorkspaceManager.get_workspace((session, notebook); allow_creation=false)
    finished = Ref(false)
    @async begin
        sleep(5)
        if !finished[] && workspace !== nothing
            Pluto.WorkspaceManager.Malt.stop(workspace.worker; exit_timeout=2, term_timeout=2)
        end
    end
    try
        Pluto.SessionActions.shutdown(session, notebook; async=false)
    finally
        finished[] = true
    end
end

function interrupt_notebook(notebook)
    any(c -> c.running || c.queued, notebook.cells) || return
    notebook.wants_to_interrupt = true
    success = Pluto.WorkspaceManager.interrupt_workspace((session, notebook); verbose=false)
    success || error("Could not interrupt notebook. Use Stop to release its process.")
end

function command(line)
    fields = split(line, '\t'; limit=2)
    action = fields[1]
    arg = length(fields)>1 ? String(base64decode(fields[2])) : ""
    if action == "appearance"
        LauncherAppearance.update!(arg)
    elseif action == "list"
        snapshot()
    elseif action == "open" || action == "new"
        nb = if action == "new"
            Pluto.SessionActions.new(session)
        else
            open_notebook(arg)
        end
        snapshot()
        emit("OPEN", notebook_url(nb))
    elseif action == "interrupt" || action == "stop"
        id = UUID(arg)
        nb = get(session.notebooks, id, nothing)
        nb === nothing && return
        (get(actions, id, "") == "Stopping…" || (action == "interrupt" && haskey(actions, id))) && return
        action_state = action == "stop" ? "Stopping…" : "Interrupting…"
        actions[id] = action_state
        @async try
            if action == "stop"
                stop_notebook(nb)
            else
                interrupt_notebook(nb)
            end
        catch e
            emit("ERROR", base64encode(sprint(showerror,e)))
        finally
            get(actions, id, "") == action_state && delete!(actions, id)
            snapshot()
        end
    else
        error("Unknown command")
    end
end
server = Pluto.run!(session)
alive = Ref(true)
poller = @async while alive[]
    LauncherAppearance.prune!()
    try snapshot() catch e; @warn "Snapshot failed" exception=e end
    sleep(1)
end

try
    for line in eachline(stdin)
        try command(line) catch e; emit("ERROR", base64encode(sprint(showerror,e))) end
    end
finally
    alive[] = false
    close(server)
end
