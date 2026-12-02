# The launcher owns this environment. Never add Pluto to the user's default project.
using Pkg, Base64

function setup_status(text)
    println("PLUTO_SETUP=", base64encode(text))
    flush(stdout)
end

try
    v"1.10" <= VERSION < v"2" || error("Julia 1.10 or newer is required.")
    root = only(ARGS)
    # Keep manifests separate across Julia minor versions and CPU architectures.
    environment = joinpath(root, "environments", "pluto-1.0.3-julia-$(VERSION.major).$(VERSION.minor)-$(Sys.ARCH)")
    mkpath(environment)
    project = joinpath(environment, "Project.toml")
    if !isfile(project)
        write(project, """
        [deps]
        Pluto = "c3e4b0f8-55cb-11ea-2926-15256bba5781"

        [compat]
        Pluto = "=1.0.3"
        """)
    end
    fresh = !isfile(joinpath(environment, "Manifest.toml"))
    setup_status(fresh ? "Setting up Pluto…" : "Preparing Pluto…")
    Pkg.activate(environment)
    # Safe to repeat after a failed download or interrupted first launch.
    Pkg.instantiate()
    setup_status("Starting Pluto…")
    # The server and notebook workers inherit this dedicated active environment.
    include(joinpath(@__DIR__, "server.jl"))
catch error
    println(stderr, "Pluto setup or session failed: ", sprint(showerror, error))
    println(stderr, "Check your internet connection and free disk space, then try again.")
    exit(1)
end
