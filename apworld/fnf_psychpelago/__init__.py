import math
from typing import Any, NamedTuple

from BaseClasses import Item, ItemClassification, Location, Region, Tutorial
from Options import OptionError
from worlds.AutoWorld import WebWorld, World

from .options import PsychPelagoOptions
from .songs import MOD_SLOTS, VANILLA_SONGS

GAME = "Friday Night Funkin Psych Engine"
BASE_ID = 727000000
MAX_CHECKS = 3
TOKEN = "Funk Token"
FILLER = "Funky Vibes"


def mod_slot_name(slot: int) -> str:
    return f"Mod Song {slot + 1:03}"


def check_name(song: str, check: int) -> str:
    return f"{song} - Check {check + 1}"


# (name, id index). The index is what keeps IDs stable.
ALL_SONG_NAMES = [(name, i) for i, name in enumerate(VANILLA_SONGS)]
ALL_SONG_NAMES += [(mod_slot_name(i), 1000 + i) for i in range(MOD_SLOTS)]

ITEM_IDS = {name: BASE_ID + i for name, i in ALL_SONG_NAMES}
ITEM_IDS[TOKEN] = BASE_ID + 5000
ITEM_IDS[FILLER] = BASE_ID + 5001
LOCATION_IDS = {check_name(name, c): BASE_ID + i * MAX_CHECKS + c
                for name, i in ALL_SONG_NAMES for c in range(MAX_CHECKS)}


class SongEntry(NamedTuple):
    name: str  # name inside Archipelago
    mod: str  # mod folder, "" for vanilla or loose mods/ songs
    song: str  # name inside the game
    vanilla: bool


class PsychPelagoItem(Item):
    game = GAME


class PsychPelagoLocation(Location):
    game = GAME


class PsychPelagoWeb(WebWorld):
    tutorials = [Tutorial("Setup Guide", "How to set up PsychPelago.", "English",
                          "setup_en.md", "setup/en", ["JuanFunkin"])]


class PsychPelagoWorld(World):
    """Friday Night Funkin' Psych Engine: unlock songs across the multiworld, clear them to send checks,
    and collect Funk Tokens to open the final song. Works with mod songs."""

    game = GAME
    web = PsychPelagoWeb()
    options_dataclass = PsychPelagoOptions
    options: PsychPelagoOptions
    item_name_to_id = ITEM_IDS
    location_name_to_id = LOCATION_IDS

    songs: list[SongEntry]
    goal: SongEntry | None  # None when the goal is to clear every song
    starting: list[SongEntry]
    token_count: int
    tokens_required: int

    def generate_early(self) -> None:
        chosen = self.options.vanilla_songs.value
        songs = [SongEntry(name, "", name, True) for name in VANILLA_SONGS if name in chosen]

        seen: set[tuple[str, str]] = set()
        slot = 0
        for raw in self.options.mod_songs.value:
            mod, separator, song = str(raw).partition("|")
            if not separator:
                mod, song = "", mod
            mod, song = mod.strip(), song.strip()
            if not song or (mod, song.lower()) in seen:
                continue
            seen.add((mod, song.lower()))
            if slot >= MOD_SLOTS:
                raise OptionError(f"{self.player_name}: at most {MOD_SLOTS} mod songs are supported.")
            songs.append(SongEntry(mod_slot_name(slot), mod, song, False))
            slot += 1

        if len(songs) < 2:
            raise OptionError(f"{self.player_name}: choose at least 2 songs (vanilla_songs / mod_songs).")
        self.songs = songs

        if self.options.goal == self.options.goal.option_all_songs:
            self.goal = None
            self.starting = self.random.sample(songs, min(self.options.starting_songs.value, len(songs)))
            self.token_count = self.tokens_required = 0
            return

        wanted = self.options.goal_song.value.strip()
        if wanted.lower() in ("", "random"):
            self.goal = self.random.choice(songs)
        else:
            def matches(entry: SongEntry) -> bool:
                full = entry.song if entry.vanilla else f"{entry.mod}|{entry.song}"
                return full.lower() == wanted.lower()

            found = next((entry for entry in songs if matches(entry)), None)
            if found is None:
                raise OptionError(f"{self.player_name}: goal_song '{wanted}' is not one of the chosen songs.")
            self.goal = found

        regular = [entry for entry in songs if entry != self.goal]
        start_count = min(self.options.starting_songs.value, len(regular))
        self.starting = self.random.sample(regular, start_count)

        # Every song except the goal and the starting ones needs an unlock item; tokens use what is left.
        room = len(regular) * self.options.checks_per_song.value - (len(regular) - start_count)
        self.token_count = min(self.options.funk_tokens.value, room)
        self.tokens_required = max(1, math.ceil(self.token_count * self.options.funk_tokens_required.value / 100))

    def create_item(self, name: str) -> PsychPelagoItem:
        classification = ItemClassification.filler if name == FILLER else ItemClassification.progression
        return PsychPelagoItem(name, classification, self.item_name_to_id[name], self.player)

    def get_filler_item_name(self) -> str:
        return FILLER

    def create_regions(self) -> None:
        menu = Region(self.origin_region_name, self.player, self.multiworld)
        self.multiworld.regions.append(menu)
        for entry in self.songs:
            if entry == self.goal:
                continue
            for check in range(self.options.checks_per_song.value):
                name = check_name(entry.name, check)
                location = PsychPelagoLocation(self.player, name, self.location_name_to_id[name], menu)
                location.access_rule = lambda state, item=entry.name: state.has(item, self.player)
                menu.locations.append(location)

        victory = PsychPelagoLocation(self.player, "Goal Song Cleared", None, menu)
        if self.goal is None:
            names = [entry.name for entry in self.songs]
            victory.access_rule = lambda state: state.has_all(names, self.player)
        else:
            victory.access_rule = lambda state: state.has(TOKEN, self.player, self.tokens_required)
        victory.place_locked_item(PsychPelagoItem("Victory", ItemClassification.progression, None, self.player))
        menu.locations.append(victory)

    def create_items(self) -> None:
        for entry in self.starting:
            self.multiworld.push_precollected(self.create_item(entry.name))

        pool = [self.create_item(entry.name) for entry in self.songs
                if entry != self.goal and entry not in self.starting]
        pool += [self.create_item(TOKEN) for _ in range(self.token_count)]
        unfilled = len(self.multiworld.get_unfilled_locations(self.player))
        pool += [self.create_item(FILLER) for _ in range(unfilled - len(pool))]
        self.multiworld.itempool += pool

    def set_rules(self) -> None:
        self.multiworld.completion_condition[self.player] = lambda state: state.has("Victory", self.player)

    def fill_slot_data(self) -> dict[str, Any]:
        def describe(entry: SongEntry) -> dict[str, Any]:
            goal = entry == self.goal
            return {
                "name": entry.name,
                "mod": entry.mod,
                "song": entry.song,
                "vanilla": entry.vanilla,
                "item": 0 if goal else self.item_name_to_id[entry.name],
                "goal": goal,
                "locations": [] if goal else [self.location_name_to_id[check_name(entry.name, c)]
                                              for c in range(self.options.checks_per_song.value)],
            }

        return {
            "songs": [describe(entry) for entry in self.songs],
            "token_item": self.item_name_to_id[TOKEN],
            "tokens_required": self.tokens_required,
            "all_songs": self.goal is None,
            "minimum_accuracy": self.options.minimum_accuracy.value,
            "minimum_difficulty": self.options.minimum_difficulty.value,
            "death_link": bool(self.options.death_link.value),
        }
