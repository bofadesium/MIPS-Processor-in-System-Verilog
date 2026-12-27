"""Random networks, and how a network lies in the processor's data memory.

    word 0            n, the number of routers, 2 to 16
    words 1 to n      the answer: the cheapest cost from router 1 to routers 1 to n, or FAR where no route leads
    word 32           m, the number of links, 0 to 70
    from word 33 on   three words for each link: from router, to router, cost (0 to 2000)

A link goes one way. The cheapest route uses at most 15 links, so it costs at most 30000, which is less than FAR.
"""
import random
from dataclasses import dataclass

WORDS = 256
FAR = 32767
MAX_ROUTERS, MAX_LINKS, MAX_COST = 16, 70, 2000
LINK_COUNT, LINKS = 32, 33  # word addresses


@dataclass(frozen=True)
class Network:
    routers: int
    links: tuple  # of (from, to, cost), with routers numbered from 1

    def memory(self, junk: random.Random) -> list[int]:
        """The data memory before a run. The program can't rely on words that nothing was promised about: they hold junk."""
        words = [junk.getrandbits(32) for _ in range(WORDS)]
        words[0], words[LINK_COUNT] = self.routers, len(self.links)
        words[LINKS:LINKS + 3 * len(self.links)] = [number for link in self.links for number in link]
        return words

    def changed(self, before: list[int], after: list[int]) -> list[int]:
        """The words of the network itself that a run has overwritten."""
        own = [0, *range(LINK_COUNT, LINKS + 3 * len(self.links))]
        return [address for address in own if before[address] != after[address]]


def two_way(links):
    return [link for a, b, cost in links for link in ((a, b, cost), (b, a, cost))]


def random_network(rng: random.Random) -> Network:
    n = rng.randint(2, MAX_ROUTERS)
    most = rng.choice([1, 9, 100, MAX_COST])  # small costs make ties likely
    cost = lambda: rng.randint(0, most)
    kind = rng.choice(["sparse", "any", "dense", "computers", "chain"])
    if kind == "computers":  # as in a real network: links work both ways, and mostly every router can be reached
        order = rng.sample(range(1, n + 1), n)
        pairs = [(order[rng.randrange(i)], order[i], cost()) for i in range(1, n)]
        pairs += [(*rng.sample(range(1, n + 1), 2), cost()) for _ in range(rng.randint(0, MAX_LINKS // 2 - len(pairs)))]
        links = two_way(pairs)
    elif kind == "chain":  # needs all n - 1 rounds, if its links are listed from the far end to the near one
        order = [1, *rng.sample(range(2, n + 1), n - 1)]
        links = [(a, b, cost()) for a, b in zip(order, order[1:])]
        links += [(a, b, MAX_COST) for a, b in (rng.sample(range(1, n + 1), 2) for _ in range(rng.randint(0, 20)))]
        links.reverse()
        return Network(n, tuple(links))
    else:
        most_links = {"sparse": n, "any": MAX_LINKS, "dense": MAX_LINKS}[kind]
        m = rng.randint(MAX_LINKS // 2 if kind == "dense" else 0, most_links)
        links = [(rng.randint(1, n), rng.randint(1, n), cost()) for _ in range(m)]
    rng.shuffle(links)
    return Network(n, tuple(links))


def corner_cases() -> list[Network]:
    most = MAX_ROUTERS
    chain = [(i, i + 1, MAX_COST) for i in range(1, most)]
    return [
        Network(2, ()),  # no links at all
        Network(2, ((1, 2, 0),)),
        Network(2, ((2, 1, 5),)),  # only the wrong way
        Network(2, ((1, 1, 0), (2, 2, 0), (1, 2, 7), (1, 2, 3))),  # links to themselves, and two links between the same routers
        Network(3, ((2, 3, 0), (3, 2, 0))),  # a loop that can't be reached
        Network(most, tuple(chain)),  # the longest and most expensive route
        Network(most, tuple(reversed(chain))),  # the same, and it needs every round
        Network(most, tuple((1 + i % most, 1 + (i * 7 + 3) % most, MAX_COST) for i in range(MAX_LINKS))),  # a full memory
    ]


def networks(count: int, seed: int) -> list[Network]:
    rng = random.Random(seed)
    return (corner_cases() + [random_network(rng) for _ in range(count)])[:count]
