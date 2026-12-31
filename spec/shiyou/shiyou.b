@moduledoc """
shiyou (仕様): what yuketsu keeps and what it owes. This is the one place to change first; `spec/check.b` holds it against the code.

    size(promises) > 0 #=> true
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
    },
    {
      name: "a layer that ends in `..` passes on what it does not name",
      says: "a layer may change a part of a service and forward the rest"
    },
    {
      name: "a program serves a socket",
      says: "the layers listen, accept, dial, read and write over TCP; a wait on a socket runs the other tasks first"
    },
    {
      name: "a program names a C function by a word of its own and talks through a pipe",
      says: "a program's own service over the C library is known by the C names it gives"
    },
    {
      name: "the kernel's list of ready numbers is a lookout",
      says: "Blood's own poller runs: pipes, sockets, clocks and calls say when they are ready"
    },
    {
      name: "a cancelled scope tells who watches it, or a scope inside it, once",
      says: "a cancelled scope ends the waits of Blood's own poller and locks"
    },
    {
      name: "a task that spins on top of the wait it blocks is refused by name",
      says: "two tasks that must truly run at once are refused by name in a test, never a hang"
    },
    {
      name: "a Blood loop on numbers is forged with what it calls, and the rest is not",
      says: "a function that is not on numbers stays on the VM and still runs"
    },
    {
      name: "the runtime's words work on one memory",
      says: "with `at.memory: addressed` Blood's own runtime runs on addresses"
    }
  ]
end

@doc """
owed: What yuketsu does not do yet, each with what it waits for.

    size(owed) > 0 #=> true
"""
def owed()
  [
    {
      name: "a frozen number loop reaches blue's native code",
      says: "`at.numbers` and `at.memory` hold for a run from source; a frozen program runs on the VM, on values",
      after: []
    },
    {
      name: "a server task that never ends serves its own client",
      says: "tasks run in turn on one stack: a server that waits again keeps the client under it from going on, and is refused by name. Processes can, once a wait inside a built-in's callback parks (blue gap G34)",
      after: []
    },
    {
      name: "a socket sends datagrams, closes one side, and reads its options",
      says: "blue has words for TCP connections only; the rest is refused by name",
      after: []
    },
    {
      name: "a program talks to a child process while the child runs",
      says: "blue runs another program to its end and reads what it said; it has no word for a child with open pipes, a signal or a process group",
      after: []
    },
    {
      name: "a generic type inside a generic type is read from JSON",
      says: "one of 110 tests of the JSON derive",
      after: []
    },
    {
      name: "two tasks wait for each other in the middle of their work",
      says: "tasks run in turn on one stack, so a task cannot wait for the one that runs it; the program stops with Blood's deadlock report. Processes can, once a wait inside a built-in's callback parks (blue gap G34)",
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
    }
  ]
end
