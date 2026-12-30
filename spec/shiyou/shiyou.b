@moduledoc """
shiyou (仕様): what yuketsu keeps and what it owes. This is the one place to change first; `spec/check.b` holds it against the code.

    size(promises) #=> 22
"""

use("retsu", [:size])

@doc """
promises: What yuketsu keeps. Each `name` is the name of a test, and `says` is the promise in plain words.

    promises[0][:name] #=> "a program runs with its own types, loops and failures"
"""
def promises()
  [
    {
      name: "a program runs with its own types, loops and failures",
      says: "a Blood program runs on blue, and nothing of Blood's toolchain takes part"
    },
    {
      name: "a whole program runs, its names found on a shelf",
      says: "a program finds its library by name, from files or from the settings"
    },
    {
      name: "without a library in the settings, `-` is refused by name",
      says: "Blood is off until a setting turns it on"
    },
    {
      name: "a program sees its own package and the packages it asks for",
      says: "packages resolve as Blood's manifests say"
    },
    {
      name: "a word nobody wrote is refused by name",
      says: "what is missing is named, never guessed"
    },
    {
      name: "operators bind as Blood's grammar says",
      says: "the grammar is Blood's own"
    },
    {
      name: "two comparisons joined by a word are not type arguments",
      says: "an ambiguous line reads as Blood reads it"
    },
    {
      name: "a brace that opens with a field is a value, wherever it stands",
      says: "a brace means one thing in each place"
    },
    {name: "a tree comes back as it was", says: "a kept parse is the parse"},
    {
      name: "a file is parsed once for its text",
      says: "the library is parsed once, then read"
    },
    {
      name: "a text comes back from its form, control characters too",
      says: "a frozen program holds the same values as a live one"
    },
    {
      name: "a return, a break and a failure each stop at their own word",
      says: "control flow is the guest's"
    },
    {
      name: "cleanups run newest first, and a trap runs none",
      says: "defer and trap mean what Blood says"
    },
    {name: "an overflow is a trap", says: "numbers keep their width"},
    {
      name: "a number of 32 bits turns within its bits",
      says: "a wrapping word wraps at its own size"
    },
    {
      name: "unsigned words hold past the signed range",
      says: "an unsigned word is unsigned"
    },
    {
      name: "a division truncates and its remainder keeps the sign",
      says: "division is the guest's, not blue's"
    },
    {
      name: "a join runs the task, and a scope runs the rest",
      says: "tasks run in turn, in one order"
    },
    {
      name: "a wait runs the task that ends it, and none is a trap",
      says: "a deadlock is said, not waited for"
    },
    {
      name: "a type takes the bytes its parts take, each at its own alignment",
      says: "sizes are what Blood's compiler gives"
    },
    {name: "lanes follow the scalar rules", says: "a vector is its lanes"},
    {
      name: "a program reads the host through its layer",
      says: "the host is reached only through a layer that can be replaced"
    }
  ]
end

@doc """
owed: What yuketsu does not do yet, each with what it waits for.

    size(owed) #=> 8
"""
def owed()
  [
    {
      name: "a text holds bytes that are not UTF-8",
      says: "a blue string cannot, so such a Blood text is refused",
      after: []
    },
    {
      name: "a frozen number loop reaches blue's native code",
      says: "the frozen program runs on the VM; native doors take numbers and flat lists only",
      after: []
    },
    {
      name: "a program serves a socket",
      says: "the layers have files, streams, clock and processes, no sockets",
      after: []
    },
    {
      name: "a generic type inside a generic type is read from JSON",
      says: "one of 110 tests of the JSON derive",
      after: []
    },
    {
      name: "two tasks wait for each other in the middle of their work",
      says: "tasks run in turn on one stack, so a task cannot wait for the one that runs it; the program stops with Blood's deadlock report",
      after: []
    },
    {
      name: "a stored view writes back into the value it came from",
      says: "a view kept in a variable is a copy; a write through a direct path does reach the owner",
      after: []
    },
    {
      name: "a map remembers the room it was asked to keep",
      says: "`capacity` answers what Blood's rule gives for the entries held; a reservation and an emptied map keep none",
      after: []
    },
    {
      name: "the second guest language uses tsugiki as it is",
      says: "tasks and vectors still know Blood",
      after: []
    }
  ]
end
