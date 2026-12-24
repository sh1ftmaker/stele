/* Lets NovaFix and Steam's overlay work together on top of DXVK.
 *
 * Both change what happens when a game calls Direct3D 9. NovaFix swaps entries in a device's function
 * table; Steam's overlay patches the functions the table points to, and looks again for every new device.
 * On Windows each device has its own table. DXVK shares one table between all devices, so with the second
 * device the overlay finds NovaFix's functions there and patches those too. Then each calls the other
 * until the stack runs out, before the game's window opens.
 *
 * This gives every device its own copy of the table, as Windows does. NovaFix loads this file by itself
 * from its "addons" folder, before the game's first device exists. Nothing else changes.
 */
#define COBJMACROS
#include <windows.h>
#include <d3d9.h>

#define BEFORE 2    /* the C++ runtime keeps two entries in front of a table */
#define METHODS 134 /* IDirect3DDevice9Ex */
#define AFTER 26    /* DXVK's own entries that follow */

typedef HRESULT (WINAPI *create_fn)(IDirect3D9 *, UINT, D3DDEVTYPE, HWND, DWORD, D3DPRESENT_PARAMETERS *, IDirect3DDevice9 **);
typedef HRESULT (WINAPI *create_ex_fn)(IDirect3D9Ex *, UINT, D3DDEVTYPE, HWND, DWORD, D3DPRESENT_PARAMETERS *, D3DDISPLAYMODEEX *, IDirect3DDevice9Ex **);

/* The tables of Direct3D itself. DXVK has one for both of its versions, Steam's overlay one for each. */
static struct { void **table; create_fn create; create_ex_fn create_ex; } factories[4];

static void own_table(void *device)
{
    void ***object = device, **table, **copy;
    MEMORY_BASIC_INFORMATION info;
    SIZE_T count = BEFORE + METHODS + AFTER, room;

    if (!object || !(table = *object)) return;
    if (!VirtualQuery(table - BEFORE, &info, sizeof(info)) || info.Type != MEM_IMAGE) return; /* has its own already */
    room = ((char *)info.BaseAddress + info.RegionSize - (char *)(table - BEFORE)) / sizeof(void *);
    if (room < BEFORE + METHODS) return;
    if (count > room) count = room;
    /* Never freed: NovaFix remembers the tables it has seen for as long as the game runs. Games make a handful of devices. */
    if (!(copy = VirtualAlloc(NULL, count * sizeof(void *), MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE))) return;
    CopyMemory(copy, table - BEFORE, count * sizeof(void *));
    InterlockedExchangePointer((void **)object, copy + BEFORE);
}

static HRESULT WINAPI create_device(IDirect3D9 *d3d, UINT adapter, D3DDEVTYPE type, HWND focus, DWORD flags,
        D3DPRESENT_PARAMETERS *parameters, IDirect3DDevice9 **device)
{
    HRESULT hr = D3DERR_INVALIDCALL;
    unsigned int i;

    for (i = 0; i < ARRAYSIZE(factories); i++)
    {
        if (factories[i].table != *(void ***)d3d) continue;
        hr = factories[i].create(d3d, adapter, type, focus, flags, parameters, device);
        if (SUCCEEDED(hr) && device) own_table(*device);
        break;
    }
    return hr;
}

static HRESULT WINAPI create_device_ex(IDirect3D9Ex *d3d, UINT adapter, D3DDEVTYPE type, HWND focus, DWORD flags,
        D3DPRESENT_PARAMETERS *parameters, D3DDISPLAYMODEEX *mode, IDirect3DDevice9Ex **device)
{
    HRESULT hr = D3DERR_INVALIDCALL;
    unsigned int i;

    for (i = 0; i < ARRAYSIZE(factories); i++)
    {
        if (factories[i].table != *(void ***)d3d) continue;
        hr = factories[i].create_ex(d3d, adapter, type, focus, flags, parameters, mode, device);
        if (SUCCEEDED(hr) && device) own_table(*device);
        break;
    }
    return hr;
}

static void replace(void **entry, void *with)
{
    DWORD access;
    if (!VirtualProtect(entry, sizeof(*entry), PAGE_READWRITE, &access)) return;
    InterlockedExchangePointer(entry, with);
    VirtualProtect(entry, sizeof(*entry), access, &access);
}

static void watch(void **table, BOOL extended)
{
    unsigned int i;

    for (i = 0; i < ARRAYSIZE(factories); i++)
    {
        if (factories[i].table == table) return;
        if (factories[i].table) continue;
        factories[i].create = (create_fn)table[16];
        if (extended) factories[i].create_ex = (create_ex_fn)table[20];
        factories[i].table = table;
        replace(table + 16, create_device);
        if (extended) replace(table + 20, create_device_ex);
        return;
    }
}

static void install(void)
{
    IDirect3D9 *(WINAPI *make)(UINT);
    HRESULT (WINAPI *make_ex)(UINT, IDirect3D9Ex **);
    WCHAR path[MAX_PATH];
    UINT length = GetSystemDirectoryW(path, MAX_PATH - 10);
    HMODULE module;
    IDirect3D9Ex *ex = NULL;
    IDirect3D9 *d3d;

    if (!length) return;
    lstrcpyW(path + length, L"\\d3d9.dll");
    if (!(module = LoadLibraryW(path))) return; /* kept loaded: NovaFix opens the same file next */
    make = (void *)GetProcAddress(module, "Direct3DCreate9");
    make_ex = (void *)GetProcAddress(module, "Direct3DCreate9Ex");
    if (make_ex && SUCCEEDED(make_ex(D3D_SDK_VERSION, &ex)) && ex)
    {
        watch(*(void ***)ex, TRUE);
        IDirect3D9Ex_Release(ex);
    }
    if (make && (d3d = make(D3D_SDK_VERSION)))
    {
        watch(*(void ***)d3d, FALSE);
        IDirect3D9_Release(d3d);
    }
}

/* NovaFix calls this once, right after loading the file and before the game's first use of Direct3D. */
__declspec(dllexport) const void * __cdecl NovaFixPlugin_Query(const void *host)
{
    static LONG done;
    if (!InterlockedExchange(&done, 1)) install();
    return NULL; /* no settings of its own */
}

BOOL WINAPI DllMain(HINSTANCE self, DWORD reason, void *reserved)
{
    if (reason == DLL_PROCESS_ATTACH) DisableThreadLibraryCalls(self);
    return TRUE;
}
