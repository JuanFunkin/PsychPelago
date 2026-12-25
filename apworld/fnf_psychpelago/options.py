from dataclasses import dataclass

from Options import Choice, DeathLink, FreeText, OptionList, OptionSet, PerGameCommonOptions, Range

from .songs import VANILLA_SONGS


class VanillaSongs(OptionSet):
    """Vanilla songs that are part of the randomizer. Leave empty to play only mod songs."""
    display_name = "Vanilla Songs"
    valid_keys = frozenset(VANILLA_SONGS)
    default = frozenset(VANILLA_SONGS)


class ModSongs(OptionList):
    """Mod songs that are part of the randomizer, written as "ModFolder|Song Name".
    The game fills this in when you export your YAML."""
    display_name = "Mod Songs"
    default = []


class StartingSongs(Range):
    """How many songs are unlocked when you start. Limited to the songs you chose
    (not counting the goal song)."""
    display_name = "Starting Songs"
    range_start = 1
    range_end = 326  # every vanilla song plus every mod slot
    default = 3


class ChecksPerSong(Range):
    """How many checks you get for clearing each song."""
    display_name = "Checks Per Song"
    range_start = 1
    range_end = 3
    default = 2


class Goal(Choice):
    """final_song: collect Funk Tokens to unlock the goal song and clear it.
    all_songs: clear every song. There are no Funk Tokens."""
    display_name = "Goal"
    option_final_song = 0
    option_all_songs = 1
    default = 0


class GoalSong(FreeText):
    """Final song. Use a vanilla song name, "ModFolder|Song Name", or "random"."""
    display_name = "Goal Song"
    default = "random"


class FunkTokens(Range):
    """Funk Tokens placed in the multiworld. They unlock the goal song.
    Lowered automatically if there is not enough room."""
    display_name = "Funk Tokens"
    range_start = 1
    range_end = 50
    default = 10


class FunkTokensRequired(Range):
    """Percentage of the Funk Tokens needed to unlock the goal song."""
    display_name = "Funk Tokens Required (%)"
    range_start = 10
    range_end = 100
    default = 80


class MinimumAccuracy(Range):
    """Accuracy needed for a clear to count. 0 means any clear counts."""
    display_name = "Minimum Accuracy"
    range_start = 0
    range_end = 100
    default = 0


class MinimumDifficulty(Choice):
    """Lowest difficulty that counts. Custom difficulties always count."""
    display_name = "Minimum Difficulty"
    option_any = 0
    option_normal = 1
    option_hard = 2
    default = 0


@dataclass
class PsychPelagoOptions(PerGameCommonOptions):
    vanilla_songs: VanillaSongs
    mod_songs: ModSongs
    starting_songs: StartingSongs
    checks_per_song: ChecksPerSong
    goal: Goal
    goal_song: GoalSong
    funk_tokens: FunkTokens
    funk_tokens_required: FunkTokensRequired
    minimum_accuracy: MinimumAccuracy
    minimum_difficulty: MinimumDifficulty
    death_link: DeathLink
