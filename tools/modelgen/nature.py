"""Baeume, Felsen, Bodenbewuchs."""
import math

from kit import *  # noqa: F401,F403

REG = {}


def n(name):
    def deco(fn):
        REG[name] = (1, 1, fn)
        return fn
    return deco


def tree(name, kind, h, dens=1.0, extra=None):
    @n(name)
    def f(m):
        m.tree(0, 0, kind, h, dens=dens)
        if extra:
            extra(m)
        return {"ao": False}


tree("tree_pine", "pine", 10.5, 1.5)
tree("tree_pine2", "pine", 8.6, 1.4)
tree("tree_cypress", "cypress", 11.0, 1.2)
tree("tree_olive", "olive", 5.2, 1.4)
tree("tree_oak", "oak", 8.4, 1.6)
tree("tree_oak2", "oak", 6.8, 1.5)
tree("tree_laurel", "laurel", 5.0, 1.4)
tree("tree_fig", "fig", 4.6, 1.2)
tree("tree_palm", "palm", 8.0, 1.2)


@n("bush_a")
def f(m):
    for k in range(5):
        a = k * 1.257
        m.card((math.cos(a) * .35, .0, math.sin(a) * .35), 1.7, 1.35, "bush", math.degrees(-a) + 90, 12, WHITE, .12, nrm=(0, 0, 0), ao=.9)
    m.card((0, .75, 0), 1.7, 1.7, "bush", 20, 88, WHITE, .1, nrm=(0, -.5, 0), base=False)
    return {"ao": False}


@n("bush_b")
def f(m):
    for k in range(5):
        a = k * 1.257
        m.card((math.cos(a) * .3, .0, math.sin(a) * .3), 1.5, 1.5, "laurel", math.degrees(-a) + 90, 10, WHITE, .12, nrm=(0, 0, 0), ao=.9)
    m.card((0, .85, 0), 1.5, 1.5, "laurel", 50, 86, WHITE, .1, nrm=(0, -.5, 0), base=False)
    return {"ao": False}


for i, (s, sy, sg) in enumerate(((1.0, .75, 9), (1.7, .60, 10), (.6, .8, 7))):
    def mk(s=s, sy=sy, sg=sg, i=i):
        @n("rock_" + "abc"[i])
        def f(m):
            m.rock(0, s * sy * .30, 0, s, (.93, .90, .86), "rubble", sy, sg, 6, .30)
            if i == 1:
                m.rock(1.3, .25, .7, .75, (.93, .90, .86), "rubble", .7, 8, 5)
                m.rock(-1.2, .2, .9, .55, (.93, .90, .86), "rubble", .7, 7, 5)
    mk()


@n("grass_a")
def f(m):
    for k in range(5):
        a = k * 2.4
        r = .55 * math.sqrt(k / 5)
        m.card((math.cos(a) * r, -.04, math.sin(a) * r), .95, .62, "grass", math.degrees(a) * 1.7, 0, WHITE, .35, ao=.95)
    return {"ao": False}


@n("grass_flowers")
def f(m):
    for k in range(4):
        a = k * 2.4
        r = .5 * math.sqrt(k / 4)
        m.card((math.cos(a) * r, -.04, math.sin(a) * r), .8, .60, "flowers" if k % 2 else "grass", math.degrees(a) * 1.7, 0, WHITE, .35, ao=.95)
    return {"ao": False}


@n("reed")
def f(m):
    for k in range(4):
        a = k * 2.4
        r = .5 * math.sqrt(k / 4)
        m.card((math.cos(a) * r, -.2, math.sin(a) * r), 1.0, 1.9, "reed", math.degrees(a) * 1.7, 0, WHITE, .3, ao=.95)
    return {"ao": False}
