# Adapter for the pinned Pluto version. Uses its existing authenticated WebSocket.
module LauncherAppearance
import Pluto
const css = Ref(get(ENV, "PLUTO_LAUNCHER_CSS", ""))
const revision = Ref(0)
const waiting = Dict{Symbol,Pluto.ClientRequest}()

function reply(request)
    Pluto.putclientupdates!(request.session, request.initiator,
        Pluto.UpdateMessage(:launcher_appearance,
            Dict("css" => css[], "revision" => revision[]), nothing, nothing, request.initiator))
end
function prune!()
    filter!(waiting) do pair
        client = pair.second.initiator.client
        haskey(pair.second.session.connected_clients, client.id) && client.stream !== nothing && Pluto.is_stream_open(client.stream)
    end
end
Pluto.responses[:launcher_appearance] = function(request)
    request.initiator === nothing && return
    prune!()
    if get(request.body, "revision", -1) == revision[]
        waiting[request.initiator.client_id] = request
    else
        reply(request)
    end
end
function update!(value)
    value == css[] && return
    css[] = value
    revision[] += 1
    prune!()
    requests = collect(values(waiting))
    empty!(waiting)
    for request in requests
        reply(request)
    end
end
end
