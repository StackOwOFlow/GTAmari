// GTAmariMap.asi: what Lua can't do for GTAmari. Buildings, walls and trees are the map, not things: single pieces,
// and rows of the same piece drawn from one list of matrices. This finds the pieces near a place, hides them and shows
// them again. A row goes as a whole: the game draws from a copy of the list it never makes again, so taking one matrix
// out changes nothing. The layouts are build 1.0.2.1's: the mod's Lua side checks the build first.
// Events in:  gtamap_near {"x","y","z","r","least","most","id"}  the pieces with a box within R of there, LEAST to MOST m long
//             gtamap_row {"e"}                            all the pieces of one row
//             gtamap_take {"e"}                           out of the picture, until gtamap_back {} puts all back
//             gtamap_size {"size"}                        you, this many times your own size; 1: as the game has you
// Events out: gtamap_sized {"size"} when you are that size. You grow from the hips: lifting you is up to the mod.
//             gtamap_list, gtamap_whole {"id","took","list":[{"key","e","i","n":in its row,"m":[12 numbers],"lo","hi"}]}
#define NOMINMAX
#include <windows.h>
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>
#include "sdk/main.h"
#include "sdk/nativecaller.h"

namespace {

constexpr uint64_t kStore = 0x0A024230;     // MapDataStore: +0x38 slots, +0x40 their size, +0x44 how many
constexpr uint64_t kRows = 0x0659D760;      // the vtable of a placement that is a row of pieces
constexpr uint64_t kRow = 0x062E6BF0;       // the vtable of the entity that draws a row
constexpr uint64_t kBuilding = 0x062E3FE0;  // the vtable of a piece placed by itself
constexpr uint64_t kSetHidden = 0x01400930;  // (entity, hidden, true): what the model-hide natives call for each entity
constexpr uint8_t kSetHiddenCode[8] = {0x56, 0x57, 0x55, 0x53, 0x48, 0x83, 0xEC, 0x28};
constexpr int kSlot = 0x30;

struct Placed {
    uint64_t section, entity, def, rows, key;   // rows: a 3 x 4 matrix each, 0x40 bytes apart; 0 for a piece by itself
    float lo[3], hi[3];                         // of all of them
    float box[6];                               // the piece's own
    float one[12];                              // the matrix of a piece by itself
    uint32_t slot, count;
};
struct Taken {
    uint64_t section, entity, def, rows, key;
    uint32_t slot;
};

std::vector<Placed> g_placed;
std::vector<Taken> g_taken;
float g_at[3] = {0, 0, 0};
float g_reach = 0;
bool g_wanted = false;
double g_took = 0;      // ms of work for the last list, over all its frames
ULONGLONG g_done = 0;

double ms() {
    LARGE_INTEGER t, f;
    QueryPerformanceCounter(&t), QueryPerformanceFrequency(&f);
    return 1000.0 * double(t.QuadPart) / double(f.QuadPart);
}
constexpr double kBudget = 1.0;   // ms a frame

bool rd(uint64_t at, void* out, size_t n) {   // fails instead of faulting when the game has let the memory go
    SIZE_T got = 0;
    return at > 0x10000 && ReadProcessMemory(GetCurrentProcess(), reinterpret_cast<void*>(at), out, n, &got) && got == n;
}

// You as a giant. The place of the clear w's in a character's matrices, where the game keeps "size - 1", was found by
// Modmee's character editor with data of KLVS and Z-ROX, and written down by Kerosene (see NOTICE.md). The game puts
// its own back, so ours is written every frame.
constexpr uint64_t kResolve = 0x0526E340;   // Entity* -> the object
constexpr uint8_t kResolveCode[6] = {0x56, 0x48, 0x83, 0xEC, 0x20, 0xE8};
constexpr uint64_t kPlayerPed = 0x6471F11FF69D8A77;
float g_size = 1, g_own = 0, g_told = 1, g_worn = 0;   // OWN: the w you had, while g_size isn't 1. TOLD: the last gtamap_sized. WORN: the w we wrote last
uint64_t g_me = 0;
constexpr uint64_t kAfter = 30000;   // ms: once yours again, it is written this long: a respawn brings the old one back
uint64_t g_reset = 0;   // until when. Also when we never changed it: a plugin that ended could have

// Writes W where the game has PED's. False when nothing there looks like it.
bool wear(uint64_t ped, float w) {
    float mine[16];
    if (!rd(ped + 0x40, mine, sizeof(mine))) return false;
    uint64_t a = 0, b = 0;
    rd(ped + 0x28, &a, 8), rd(ped + 0x38, &b, 8);
    bool done = false;
    for (uint64_t m : {ped + 0x40, a ? a + 0x160 : 0, a ? a + 0x1E0 : 0, b ? b + 0x50 : 0}) {
        float now[16];
        if (!rd(m, now, sizeof(now)) || now[7] != now[11] || !(now[7] > -0.3f && now[7] < 100)) continue;
        bool same = true;
        for (int k = 12; k < 14; k++) same &= now[k] - mine[k] < 1 && mine[k] - now[k] < 1;
        if (!same) continue;   // it was read just now, so it can be written
        float* to = reinterpret_cast<float*>(m);
        to[7] = to[11] = w;
        done = true;
    }
    return done;
}

// Gives the one we changed their own back, if they are still there.
void undress() {
    float w = 0;
    if (g_me && rd(g_me + 0x5C, &w, 4) && w == g_worn) wear(g_me, g_own);
    g_me = 0;
}

void resize() {
    if (g_size == 1 && GetTickCount64() > g_reset) {
        g_me = 0;
        return;
    }
    const uint64_t at = reinterpret_cast<uint64_t>(getGameBase()) + kResolve;
    uint8_t code[sizeof(kResolveCode)];
    if (!rd(at, code, sizeof(code)) || memcmp(code, kResolveCode, sizeof(code))) return;
    alignas(16) Entity me = vh::invoke<Entity>(kPlayerPed);
    const uint64_t ped = me.valid() ? reinterpret_cast<uint64_t (*)(Entity*)>(at)(&me) : 0;
    float w = 0;
    if (!rd(ped + 0x5C, &w, 4)) return;
    if (ped != g_me) {
        undress();   // you switched to the other character
        g_me = ped;
        g_own = w > -0.3f && w < 0.3f ? w : 0;   // more: left over from a plugin that ended without giving it back
    }
    g_worn = (1 + g_own) * g_size - 1;
    const bool done = wear(ped, g_worn);
    if (!done || g_told == g_size) return;
    g_told = g_size;
    char s[48];
    snprintf(s, sizeof(s), "{\"size\":%.3f}", g_size);
    eventEmit("gtamap_sized", s);
}

// The blue ball, the same way: a thing has those w's too. kResolve calls kAny and gives only characters.
constexpr uint64_t kAny = 0x004372D0;
constexpr uint8_t kAnyCode[8] = {0x41, 0x57, 0x41, 0x56, 0x41, 0x54, 0x56, 0x57};
alignas(16) Entity g_ball;
float g_round = 1, g_round_told = 0;
uint64_t object(Entity* e) {
    const uint64_t at = reinterpret_cast<uint64_t>(getGameBase()) + kAny;
    uint8_t code[sizeof(kAnyCode)];
    if (!e->valid() || !rd(at, code, sizeof(code)) || memcmp(code, kAnyCode, sizeof(code))) return 0;
    return reinterpret_cast<uint64_t (*)(Entity*)>(at)(e);
}
void inflate() {
    if (!g_ball.valid()) return;
    const uint64_t it = object(&g_ball);
    if (!it || !wear(it, g_round - 1) || g_round_told == g_round) return;
    g_round_told = g_round;
    char s[48];
    snprintf(s, sizeof(s), "{\"size\":%.3f}", g_round);
    eventEmit("gtamap_balled", s);
}

// The next frame.
void frame() {
    scriptWait(0);
    resize();
    inflate();
}

// The box of a piece in the world.
void extent(const float* m, const float* box, float* lo, float* hi) {
    for (int k = 0; k < 3; k++) {
        lo[k] = hi[k] = m[k * 4 + 3];
        for (int j = 0; j < 3; j++) {
            const float u = m[k * 4 + j] * box[j], v = m[k * 4 + j] * box[j + 3];
            lo[k] += std::min(u, v), hi[k] += std::max(u, v);
        }
    }
}

// Runs as the plugin's script and gives the frame back whenever its millisecond is up.
void index(float x, float y, float reach, std::vector<Placed>* out) {
    double began = ms(), worked = 0;
    auto breathe = [&] {
        const double now = ms();
        if (now - began < kBudget) return;
        worked += now - began;
        frame();
        began = ms();
    };
    const uint64_t base = reinterpret_cast<uint64_t>(getGameBase()), store = base + kStore;
    uint64_t slots = 0;
    uint32_t dims[2];
    if (!rd(store + 0x38, &slots, 8) || !rd(store + 0x40, dims, 8) || dims[0] != kSlot || dims[1] > 1000000) return;
    std::vector<uint8_t> all(size_t(dims[1]) * kSlot);
    for (size_t at = 0; at < all.size(); at += 0x10000) {
        breathe();
        const size_t n = std::min(size_t(0x10000), all.size() - at);
        if (!rd(slots + at, &all[at], n)) memset(&all[at], 0, n);
    }
    std::vector<uint64_t> list;
    for (uint32_t i = 0; i < dims[1]; i++) {
        if (i % 256 == 0) breathe();
        uint64_t section;
        memcpy(&section, &all[size_t(i) * kSlot], 8);
        struct { uint64_t vt, list; uint32_t count, slot; } h;
        if (!section || !rd(section, &h, sizeof(h)) || (h.slot & 0xFFFFFF) != i || !h.count || h.count > 5000) continue;
        list.resize(h.count);
        if (!rd(h.list, list.data(), h.count * 8)) continue;
        breathe();
        for (uint64_t e : list) {
            uint64_t kind = 0, model = 0;
            float box[8];
            Placed p{};
            if (!rd(e, &kind, 8) || (kind != base + kBuilding && kind != base + kRow) || !rd(e + 0x20, &model, 8) ||
                !rd(model + 0x30, box, sizeof(box)) || !rd(model + 0x60, &p.key, 8)) continue;
            p.section = section, p.entity = e, p.slot = i;
            memcpy(p.box, box, 12), memcpy(p.box + 3, box + 4, 12);
            if (kind == base + kBuilding) {
                float t[15];   // the three axes, 16 bytes each, then the place in its 32 m square
                int16_t square[2];
                if (!rd(e + 0x40, t, sizeof(t)) || !rd(e + 0x7C, square, 4)) continue;
                for (int k = 0; k < 3; k++)
                    for (int j = 0; j < 3; j++) p.one[k * 4 + j] = t[j * 4 + k];
                p.one[3] = t[12] + 32.0f * square[0], p.one[7] = t[13] + 32.0f * square[1], p.one[11] = t[14];
                p.count = 1;
                extent(p.one, p.box, p.lo, p.hi);
            } else {
                struct { float lo[4], hi[4]; uint64_t def; } b;
                uint16_t count = 0;
                if (!rd(e + 0xF0, &b, sizeof(b)) || !rd(b.def, &kind, 8) || kind != base + kRows || !rd(b.def + 0x90, &p.rows, 8) ||
                    !rd(b.def + 0x98, &count, 2) || !p.rows || !count) continue;
                p.def = b.def, p.count = count;
                memcpy(p.lo, b.lo, 12), memcpy(p.hi, b.hi, 12);
            }
            if (!(p.lo[0] - reach < x && p.hi[0] + reach > x && p.lo[1] - reach < y && p.hi[1] + reach > y)) continue;
            out->push_back(p);
        }
    }
    g_took = worked + ms() - began;
}

double num(const char* json, const char* name, double none) {
    char want[32];
    snprintf(want, sizeof(want), "\"%s\":", name);
    const char* at = strstr(json, want);
    return at ? strtod(at + strlen(want), nullptr) : none;
}
uint64_t hex(const char* json, const char* name) {   // "name":"0x..."
    char want[32];
    snprintf(want, sizeof(want), "\"%s\":\"", name);
    const char* at = strstr(json, want);
    return at ? strtoull(at + strlen(want), nullptr, 16) : 0;
}

// Drawn now, and not a coarse stand-in for something far away. A stand-in has the distance its details take over at.
bool real(uint64_t entity) {
    uint64_t drawn = 0;
    uint16_t takes_over = 1;
    return rd(entity + 0x28, &drawn, 8) && drawn && rd(entity + 0x8A, &takes_over, 2) && !takes_over;
}

// Piece I of P at M, for a list; false when the list is full.
bool put(std::string* s, const Placed& p, uint32_t i, const float* m) {
    if (s->size() > 31500) return false;
    char b[512];
    snprintf(b, sizeof(b), "%s{\"key\":\"0x%llX\",\"e\":\"0x%llX\",\"i\":%u,\"n\":%u,\"m\":[%.4f,%.4f,%.4f,%.3f,%.4f,%.4f,%.4f,%.3f,%.4f,%.4f,%.4f,%.3f],"
             "\"lo\":[%.2f,%.2f,%.2f],\"hi\":[%.2f,%.2f,%.2f]}",
             s->back() == '[' ? "" : ",", (unsigned long long)p.key, (unsigned long long)p.entity, i, p.count, m[0], m[1], m[2], m[3], m[4], m[5], m[6], m[7],
             m[8], m[9], m[10], m[11], p.box[0], p.box[1], p.box[2], p.box[3], p.box[4], p.box[5]);
    *s += b;
    return true;
}

bool taken(uint64_t entity) {
    for (auto& t : g_taken) if (t.entity == entity) return true;
    return false;
}

// Asks for a new look at the map round here, and answers from the last one.
void onNear(const char*, const char* json, void*) {
    const float at[3] = {float(num(json, "x", 0)), float(num(json, "y", 0)), float(num(json, "z", 0))};
    const float r = float(num(json, "r", 30)), most = float(num(json, "most", 30)), least = float(num(json, "least", 0));
    g_at[0] = at[0], g_at[1] = at[1], g_reach = r + 40;
    char b[512];
    snprintf(b, sizeof(b), "{\"id\":%d,\"took\":%.1f,\"age\":%llu,\"all\":%zu,\"list\":[", int(num(json, "id", 0)), g_took,
             g_done ? GetTickCount64() - g_done : 0, g_placed.size());
    std::string s = b;
    std::vector<uint8_t> rows;
    struct Found { const Placed* p; uint32_t i; float m[12], away; };
    std::vector<Found> found;
    for (auto& p : g_placed) {
        bool off = std::max({p.box[3] - p.box[0], p.box[4] - p.box[1], p.box[5] - p.box[2]}) < least;
        for (int k = 0; k < 3; k++) off |= p.lo[k] - r > at[k] || p.hi[k] + r < at[k] || p.box[k + 3] - p.box[k] > most;
        if (off || taken(p.entity) || !real(p.entity)) continue;
        rows.resize(p.count * 0x40);
        if (!p.rows) memcpy(rows.data(), p.one, sizeof(p.one));
        else if (!rd(p.rows, rows.data(), rows.size())) continue;
        for (uint32_t i = 0; i < p.count; i++) {
            Found f{&p, i};
            float lo[3], hi[3];
            memcpy(f.m, &rows[i * 0x40], sizeof(f.m));
            extent(f.m, p.box, lo, hi);
            for (int k = 0; k < 3; k++) {
                const float d = std::max({lo[k] - at[k], at[k] - hi[k], 0.0f});
                f.away += d * d;
            }
            if (f.away <= r * r) found.push_back(f);
        }
    }
    std::sort(found.begin(), found.end(), [](const Found& a, const Found& b) { return a.away < b.away; });   // the answer holds only so many
    for (auto& f : found) if (!put(&s, *f.p, f.i, f.m)) break;
    s += "]}";
    eventEmit("gtamap_list", s.c_str());
    g_wanted = true;
}

// Is it still what it was? The game lets sections go when you leave, and loads them again as they were made.
bool there(const Taken& t) {
    const uint64_t base = reinterpret_cast<uint64_t>(getGameBase());
    uint64_t slots = 0, section = 0, kind = 0, rows = 0, model = 0, key = 0;
    return rd(base + kStore + 0x38, &slots, 8) && rd(slots + uint64_t(t.slot) * kSlot, &section, 8) && section == t.section &&
           rd(t.entity, &kind, 8) && kind == base + (t.rows ? kRow : kBuilding) && rd(t.entity + 0x20, &model, 8) &&
           rd(model + 0x60, &key, 8) && key == t.key && (!t.rows || (rd(t.def + 0x90, &rows, 8) && rows == t.rows));
}

void show(uint64_t entity, bool on) {
    const uint64_t at = reinterpret_cast<uint64_t>(getGameBase()) + kSetHidden;
    if (memcmp(reinterpret_cast<void*>(at), kSetHiddenCode, sizeof(kSetHiddenCode)) == 0)
        reinterpret_cast<void (*)(uint64_t, bool, bool)>(at)(entity, !on, true);
}
// Hides P. False when it isn't there any more, or hidden already.
bool take(const Placed& p) {
    Taken t{p.section, p.entity, p.def, p.rows, p.key, p.slot};
    if (taken(p.entity) || !there(t)) return false;
    show(t.entity, false);
    g_taken.push_back(t);
    return true;
}

const Placed* placed(uint64_t entity) {
    for (auto& p : g_placed) if (p.entity == entity) return &p;
    return nullptr;
}

void onTake(const char*, const char* json, void*) {
    const Placed* p = placed(hex(json, "e"));
    if (!p || !take(*p)) return;
    // Its stand-in would show up in its place: that goes too, unless it stands for more than this.
    uint64_t parent = 0;
    uint16_t children = 0;
    if (rd(p->entity + 0x80, &parent, 8) && parent && rd(parent + 0x8C, &children, 2) && children == 1 && (p = placed(parent))) take(*p);
}

void onRow(const char*, const char* json, void*) {
    const Placed* p = placed(hex(json, "e"));
    std::vector<uint8_t> rows(p ? p->count * 0x40 : 0);
    if (!p || !p->rows || !rd(p->rows, rows.data(), rows.size())) return;
    std::string s = "{\"list\":[";
    float m[12];
    for (uint32_t i = 0; i < p->count; i++) {
        memcpy(m, &rows[i * 0x40], sizeof(m));
        if (!put(&s, *p, i, m)) return;
    }
    eventEmit("gtamap_whole", (s + "]}").c_str());
}

void onSize(const char*, const char* json, void*) {
    const double s = num(json, "size", 1);
    g_size = s >= 1 && s <= 60 ? float(s) : 1;
    if (g_size == 1) g_reset = GetTickCount64() + kAfter;
}

void onBall(const char*, const char* json, void*) {
    const double s = num(json, "size", 1);
    g_ball.a = hex(json, "a"), g_ball.b = hex(json, "b");
    g_round = s >= 0.1 && s <= 400 ? float(s) : 1;
    g_round_told = 0;
}

void onBack(const char*, const char*, void*) {
    for (auto& t : g_taken) {
        if (!there(t)) continue;
        show(t.entity, true);
    }
    g_taken.clear();
}

}  // namespace

BOOL APIENTRY DllMain(HMODULE module, DWORD why, void*) {
    static HMODULE self;
    if (why == DLL_PROCESS_ATTACH) {
        self = module;
        scriptRegister(module, [] {
            eventSubscribe(self, "gtamap_near", onNear, nullptr);
            eventSubscribe(self, "gtamap_row", onRow, nullptr);
            eventSubscribe(self, "gtamap_take", onTake, nullptr);
            eventSubscribe(self, "gtamap_back", onBack, nullptr);
            eventSubscribe(self, "gtamap_size", onSize, nullptr);
            eventSubscribe(self, "gtamap_ball", onBall, nullptr);
            for (;; frame()) {
                if (!g_wanted) continue;
                g_wanted = false;
                static std::vector<Placed> found;   // static: a fiber that is ended doesn't unwind
                found.clear();
                index(g_at[0], g_at[1], g_reach, &found);
                g_placed.swap(found);
                g_done = GetTickCount64();
            }
        });
    } else if (why == DLL_PROCESS_DETACH) {
        scriptUnregister(module);
        undress();
    }
    return TRUE;
}
