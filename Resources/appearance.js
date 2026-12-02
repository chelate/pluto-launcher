// One outstanding request on Pluto's authenticated connection: no polling timer.
let generation = 0;
export default function environment({ client }) {
    const current = ++generation;
    (async () => {
        let revision = -1;
        while (current === generation) {
            const response = await client.send("launcher_appearance", { revision });
            if (current !== generation) return;
            const { css, revision: next } = response.message;
            revision = next;
            let style = document.getElementById("pluto-launcher-appearance");
            if (css) {
                if (!style) {
                    style = document.createElement("style");
                    style.id = "pluto-launcher-appearance";
                    document.head.appendChild(style);
                }
                style.textContent = css;
            } else {
                style?.remove();
            }
            window.dispatchEvent(new Event("resize"));
        }
    })().catch(error => console.debug("Launcher appearance connection ended", error));
    const noop = () => false;
    return { custom_editor_header_component: noop, custom_welcome: noop,
        custom_recent: noop, custom_filepicker: noop };
}
