"""Summary of the physics bench: one line per scenario and engine, in French.

Usage: python -I resume.py resultats.jsonl
Exit code 1 if a scenario was not replayed identically.
"""
import json
import sys

ENGINES = ["GodotPhysics3D", "Jolt Physics"]
LABELS = {
    "contact_tiles": "pose, sol en blocs",
    "contact_tiles_m0": "pose, blocs sans marge",
    "contact_mesh": "pose, sol en maillage",
    "hover_tiles": "suspendu, sol en blocs",
    "hover_tiles_m0": "suspendu, blocs sans marge",
    "hover_mesh": "suspendu, sol en maillage",
    "jump_tiles": "saut 2,5 m sur blocs",
    "jump_tiles_m0": "saut sur blocs sans marge",
    "jump_mesh": "saut 2,5 m sur maillage",
    "wall_mesh": "longe un mur en maillage",
    "wall_boxes": "longe un mur en blocs",
    "wall_boxes_m0": "mur en blocs sans marge",
    "perf12": "12 karts en cercle",
    "perf24": "24 karts en cercle",
    "rays": "20 000 rayons par tick",
    "idle_empty": "a vide, monde vide",
    "idle_mesh": "a vide, sol 80 000 triangles",
}


def main(path: str) -> int:
    groups: dict[tuple[str, str], list[dict]] = {}
    order: list[str] = []
    with open(path, encoding="utf-8") as results:
        for line in results:
            line = line.strip().removeprefix("RESULT ")
            if not line:
                continue
            run = json.loads(line)
            if run["scenario"] not in order:
                order.append(run["scenario"])
            groups.setdefault((run["scenario"], run["engine"]), []).append(run)

    header = f"{'cas':30} {'moteur':15} {'rejoue':>7} {'accrocs':>8} {'karts us/tick':>14} {'tick us':>9}"
    print(header)
    print("-" * len(header))
    all_identical = True
    for scenario in order:
        for engine in ENGINES:
            runs = groups.get((scenario, engine))
            if not runs:
                continue
            identical = all(r["same_in_process"] for r in runs) \
                and len({r["hash_run1"] for r in runs}) == 1
            all_identical = all_identical and identical
            first = runs[0]
            glitches = first["snags"] + first["wall_snags"] + first["airborne"] + first["bad_normals"]
            update = sum(r["update_us_per_tick"] for r in runs) / len(runs)
            tick = sum(r["wall_us_per_tick"] for r in runs) / len(runs)
            rays_per_tick = first["rays"] / first["ticks"]
            update_text = f"{update / rays_per_tick:.2f}/rayon" if scenario == "rays" else f"{update:.1f}"
            print(f"{LABELS.get(scenario, scenario):30} {engine:15} "
                  f"{'oui' if identical else 'NON':>7} {glitches:>8} {update_text:>14} {tick:>9.1f}")
    return 0 if all_identical else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
