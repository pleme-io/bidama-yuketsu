@moduledoc """
yado: the machine under a guest program. The guest's own library holds its services, its test layers and its files in memory; only the live layers reach the system, and they reach it through these words. Each answers a system error number and a value, zero for none, and an open file is a number in a table.

    host_word("host_exists", ["/nowhere/at/all"]) #=> [0, false]
"""

OPEN = cell({next: 3, held: {}})

NOT_FOUND = 2
IO_FAULT = 5
BAD_FILE = 9
EXISTS = 17
NOT_DIR = 20
IS_DIR = 21
NOT_EMPTY = 66

@doc """
host_word: a word of the live layers: a file, a stream, the environment or the source of random bytes.

    host_word("host_hear", []) #=> ""
"""
def host_word(name, xs)
  f = get(WORDS, name)
  if f.nil?
    raise(:unabsorbed, "the machine word `#{name}`")
  end
  f(*xs)
end

def guarded(path, f)
  if not path_exists(path)
    [NOT_FOUND, nil]
  else
    f() rescue [IO_FAULT, nil]
  end
end

def whole(path)
  if is_dir?(path)
    [IS_DIR, []]
  elsif not path_exists(path)
    [NOT_FOUND, []]
  else
    [0, read_bytes(path)] rescue [13, []]
  end
end

def put_whole(path, bytes)
  if is_dir?(path)
    IS_DIR
  elsif not is_dir?(folder(path))
    NOT_FOUND
  else
    begin
      write_bytes(path, bytes)
      0
    rescue _
      13
    end
  end
end

def folder(path)
  d = path_dirname(path)
  if d.nil? or d == ""
    "."
  else
    d
  end
end

@doc """
status_of: a file as numbers: the error, 0 for a file or 1 for a directory, its length and when it last changed, in nanoseconds.
"""
def status_of(path)
  if not path_exists(path)
    [NOT_FOUND, 0, 0, 0]
  elsif is_dir?(path)
    [0, 1, 0, file_mtime_ms(path) * 1_000_000]
  else
    [0, 0, file_size(path), file_mtime_ms(path) * 1_000_000]
  end
end

@doc """
unlocked: open a file. `how` says what may be done with it, by its name, such as `Read` or `Append`.
"""
def unlocked(path, how)
  there = path_exists(path)
  makes = member?(
    how,
    %w[
      ReadWriteCreate
      ReadWriteCreateNoFollow
      ReadCreate
      Truncate
      Append
      CreateNew
      ReadWriteCreateNew
      ReadWriteCreateTrunc
    ]
  )
  empties = member?(how, %w[Truncate ReadWriteCreateTrunc])
  if there and member?(how, %w[CreateNew ReadWriteCreateNew])
    [EXISTS, 0]
  elsif there and
      is_dir?(path) and
      not starts_with?(how, "ReadOnly") and
      how != "Read"
    [IS_DIR, 0]
  elsif not there and not makes
    [NOT_FOUND, 0]
  else
    why = if not there or empties
      put_whole(path, [])
    else
      0
    end
    if why != 0
      [why, 0]
    else
      t = cell_get(OPEN)
      cell_put(
        OPEN,
        {next: t.next + 1, held: assoc(t.held, t.next, {path:, how:, at: 0})}
      )
      [0, t.next]
    end
  end
end

def held(fd)
  get(cell_get(OPEN).held, fd)
end

def keep(fd, h)
  t = cell_get(OPEN)
  cell_put(OPEN, {next: t.next, held: assoc(t.held, fd, h)})
end

def shut(fd)
  t = cell_get(OPEN)
  if get(t.held, fd).nil?
    BAD_FILE
  else
    cell_put(OPEN, {next: t.next, held: dissoc(t.held, fd)})
    0
  end
end

def read_from(fd, at, n)
  h = held(fd)
  if h.nil?
    [BAD_FILE, []]
  elsif is_dir?(h.path)
    [IS_DIR, []]
  else
    bs = read_bytes(h.path, at, n)
    [0, bs]
  end
end

def read_next(fd, n)
  h = held(fd)
  if h.nil?
    [BAD_FILE, []]
  else
    r = read_from(fd, h.at, n)
    keep(fd, assoc(h, :at, h.at + length(r[1])))
    r
  end
end

def write_over(fd, at, bytes)
  h = held(fd)
  if h.nil? or starts_with?(h.how, "Read") and not contains?(h.how, "Write")
    BAD_FILE
  else
    old = read_bytes(h.path)
    gap = map((_) -> 0, range(max_of(0, at - length(old))))
    put_whole(
      h.path,
      append(
        take(at, append(old, gap)),
        append(bytes, drop(at + length(bytes), old))
      )
    )
  end
end

def max_of(a, b)
  if a < b
    b
  else
    a
  end
end

def write_next(fd, bytes)
  h = held(fd)
  if h.nil?
    BAD_FILE
  else
    at = if h.how == "Append"
      file_size(h.path)
    else
      h.at
    end
    why = write_over(fd, at, bytes)
    keep(fd, assoc(h, :at, at + length(bytes)))
    why
  end
end

def cut_to(fd, n)
  h = held(fd)
  if h.nil?
    BAD_FILE
  else
    old = read_bytes(h.path)
    put_whole(
      h.path,
      append(take(n, old), map((_) -> 0, range(max_of(0, n - length(old)))))
    )
  end
end

def gone(path)
  if not path_exists(path)
    NOT_FOUND
  elsif is_dir?(path) and length(ls(path)) > 0
    NOT_EMPTY
  else
    rm_rf(path)
    0
  end
end

def folder_made(path)
  if path_exists(path)
    EXISTS
  elsif not is_dir?(folder(path))
    NOT_FOUND
  else
    mkdir(path)
    0
  end
end

def folders_made(path)
  if path_exists(path) and not is_dir?(path)
    EXISTS
  else
    mkdir_p(path)
    0
  end
end

def moved(from, to)
  if not path_exists(from) or not is_dir?(folder(to))
    NOT_FOUND
  else
    rename_file(from, to)
    0
  end
end

def names_in(path)
  if not path_exists(path)
    [NOT_FOUND, []]
  elsif not is_dir?(path)
    [NOT_DIR, []]
  else
    [0, map(path_basename, ls(path))]
  end
end

def said(fd, text)
  if fd == 2
    write_stderr(text)
  else
    write_stdout(text)
  end
  0
end

def heard()
  l = read_line_stdin
  if l.nil?
    ""
  else
    "#{l}#{line_break}"
  end
end

def setting(name)
  v = getenv(name)
  [v != nil, to_s(v)]
end

def sent(fd, bytes)
  text = bytes_text(bytes) rescue nil
  if text.nil?
    write_bytes(
      if fd == 2
        "/dev/stderr"
      else
        "/dev/stdout"
      end,
      bytes
    )
    0
  else
    said(fd, text)
  end
end

def argument(i)
  xs = cell_get(GIVEN)
  if i >= 0 and i < length(xs)
    [true, xs[i]]
  else
    [false, ""]
  end
end

GIVEN = cell(argv)

@doc """
given: the arguments a program sees as its own.

    given(["a"]) #=> ["a"]
"""
def given(xs)
  cell_put(GIVEN, xs)
end

SELF = bit_and(now_ns, 4_194_303)

@doc """
ran: another program run to its end, no shell between: why it did not start, how it ended, whether its time ran out, and what it said.

    ran("/nowhere/at/all", [], "", [], false, 0)[0] #=> 2
"""
def ran(program, args, dir, vars, alone, limit)
  asked = append([program], args)
  words = if dir == "" and not alone
    asked
  else
    append(
      ["/usr/bin/env"],
      append(
        append(
          if alone
            ["-i"]
          else
            []
          end,
          if dir == ""
            []
          else
            ["-C", dir]
          end
        ),
        append(vars, asked)
      )
    )
  end
  got = if limit > 0
    exec_within(limit, *words)
  else
    exec_capture(*words)
  end
  if got.status == 127 and first(words) != program
    [NOT_FOUND, 0, false, "", ""]
  else
    [0, got.status, limit > 0 and got.timed_out, got.stdout, got.stderr]
  end
rescue _
  [NOT_FOUND, 0, false, "", ""]
end

WORDS = {
  "host_run" => ran,
  "host_exists" => (p) -> [0, path_exists(p)],
  "host_read" => whole,
  "host_write" => put_whole,
  "host_status" => status_of,
  "host_open" => (p, how) -> unlocked(p, how.v),
  "host_path" => fn(fd)
    if held(fd).nil?
      ""
    else
      held(fd).path
    end
  end,
  "host_read_next" => read_next,
  "host_read_at" => read_from,
  "host_write_next" => write_next,
  "host_write_at" => write_over,
  "host_truncate" => cut_to,
  "host_close" => shut,
  "host_remove" => gone,
  "host_remove_tree" => fn(p)
    rm_rf(p)
    0
  end,
  "host_make_dir" => folder_made,
  "host_make_dirs" => folders_made,
  "host_rename" => moved,
  "host_list" => names_in,
  "host_say" => said,
  "host_put" => sent,
  "host_hear" => () -> heard,
  "host_tty" => is_terminal,
  "host_var" => setting,
  "host_arg" => argument,
  "host_wall" => () -> now_ns,
  "host_cwd" => () -> cwd,
  "host_self" => () -> SELF,
  "host_random" => random_bytes
}

test "a file is written, read back by number and removed"
  dir = temp_dir("yado")
  path = "#{dir}/a"
  assert host_word("host_open", [path, {v: "Read"}]) == [NOT_FOUND, 0]
  assert put_whole(path, [1, 2, 3]) == 0
  r = unlocked(path, "ReadWrite")
  assert r[0] == 0
  assert read_next(r[1], 2) == [0, [1, 2]]
  assert read_next(r[1], 9) == [0, [3]]
  assert read_next(r[1], 9) == [0, []]
  assert write_over(r[1], 5, [9]) == 0
  assert whole(path) == [0, [1, 2, 3, 0, 0, 9]]
  assert shut(r[1]) == 0
  assert shut(r[1]) == BAD_FILE
  assert gone(path) == 0
  assert gone(path) == NOT_FOUND
end

test "a directory refuses what only a file does"
  dir = temp_dir("yado")
  assert whole(dir) == [IS_DIR, []]
  assert folder_made(dir) == EXISTS
  assert folder_made("#{dir}/a/b") == NOT_FOUND
  assert folders_made("#{dir}/a/b") == 0
  assert gone("#{dir}/a") == NOT_EMPTY
  assert names_in(dir) == [0, ["a"]]
  assert names_in("#{dir}/none") == [NOT_FOUND, []]
end

def kind_of(f)
  f()
  nil
rescue e
  e.kind
end

test "a word nobody wrote is refused by name"
  assert kind_of(() -> host_word("host_none", [])) == :unabsorbed
end

test "input, random bytes and the terminal answer", {
  kind: :integration,
  allow: %i[entropy environment terminal]
}
  stdin_push(["one"])
  assert host_word("host_hear", []) == unlines(["one"])
  assert host_word("host_hear", []) == ""
  stdin_pop
  assert length(host_word("host_random", [4])) == 4
  assert host_word("host_tty", [9]) == false
end
