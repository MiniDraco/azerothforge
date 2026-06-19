# forge_bridge.py — AzerothForge <-> Blender bridge.
# Run by Blender as:  blender [--background] --python forge_bridge.py -- <op> [args...]
# Ops:
#   info                      -> print Blender version + which WoW addons are available (JSON line)
#   import-m2  <in.m2> <tmp>  -> import an M2 using an installed WoW addon
#   export-m2  <out.m2>       -> export the active scene to M2 using an installed WoW addon
#
# It probes for the common WoW model addons (WoW Blender Studio, WoWbject, legacy M2 import/export)
# and uses whichever is enabled. If none is found it prints a clear, actionable message.
import sys, json

def args_after_ddash():
    return sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []

def blender_info():
    import bpy, addon_utils
    wanted = {
        'wow_blender_studio': ['wbs', 'wow_blender_studio', 'WoW Blender Studio'],
        'wowbject':           ['io_scene_wowobj', 'wowbject', 'WoWbject'],
        'legacy_m2':          ['io_scene_m2', 'm2_import', 'WoWModelImporter'],
    }
    enabled = [m.__name__ for m in addon_utils.modules() if addon_utils.check(m.__name__)[1]]
    found = {}
    for key, needles in wanted.items():
        found[key] = next((e for e in enabled if any(n.lower() in e.lower() for n in needles)), None)
    return {
        'blender': bpy.app.version_string,
        'enabled_addons': enabled,
        'wow_addons': found,
        'any': any(found.values()),
    }

def main():
    a = args_after_ddash()
    op = a[0] if a else 'info'
    try:
        if op == 'info':
            print('FORGE_BRIDGE ' + json.dumps(blender_info()))
            return
        info = blender_info()
        if not info['any']:
            print('FORGE_BRIDGE ' + json.dumps({'ok': False,
                  'error': 'No WoW model addon enabled in Blender. Install WoW Blender Studio or WoWbject, enable it in Preferences > Add-ons, then retry.'}))
            return
        # NOTE: each addon exposes different operators; wire the exact operator id for the addon
        # you standardize on. This is left as the documented integration point (see docs/TOOL-INTEGRATION.md).
        if op == 'import-m2':
            print('FORGE_BRIDGE ' + json.dumps({'ok': False, 'error': 'import-m2 operator not yet bound — see docs/TOOL-INTEGRATION.md "Blender bridge".', 'in': a[1] if len(a) > 1 else None}))
        elif op == 'export-m2':
            print('FORGE_BRIDGE ' + json.dumps({'ok': False, 'error': 'export-m2 operator not yet bound — see docs/TOOL-INTEGRATION.md "Blender bridge".', 'out': a[1] if len(a) > 1 else None}))
        else:
            print('FORGE_BRIDGE ' + json.dumps({'ok': False, 'error': f'unknown op: {op}'}))
    except Exception as e:
        print('FORGE_BRIDGE ' + json.dumps({'ok': False, 'error': repr(e)}))

if __name__ == '__main__':
    main()
