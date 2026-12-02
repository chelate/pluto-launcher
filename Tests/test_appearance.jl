using Test
import Pluto
include("../Resources/appearance.jl")
const A = LauncherAppearance
session = Pluto.ServerSession()
client = Pluto.ClientSession(:appearance_test, IOBuffer())
session.connected_clients[client.id] = client
function request(revision)
    Pluto.responses[:launcher_appearance](Pluto.ClientRequest(session=session, notebook=nothing,
        body=Dict("revision"=>revision), initiator=Pluto.Initiator(client, :test)))
end
function response()
    Pluto.MsgPack.unpack(take!(client.stream))
end
@testset "Appearance subscriptions" begin
    request(-1)
    @test response()["message"]["css"] == ""
    request(0)
    @test position(client.stream) == 0
    @test length(A.waiting) == 1
    A.update!("main {max-width: 1200px}")
    @test response()["message"]["revision"] == 1
    @test isempty(A.waiting)
    request(1)
    A.update!(A.css[])
    @test position(client.stream) == 0
    A.update!("")
    @test response()["message"]["css"] == ""
    request(2)
    close(client.stream)
    A.prune!()
    @test isempty(A.waiting)
end
