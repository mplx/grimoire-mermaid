# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <jennifer@mplx.dev>
# pragma-jennifer-version: >=0.29.0

/**
 * Bounded concurrent work for plugins: `work` calls a worker for every item, up
 * to `jobs` at a time, and reports the first failure in item order.
 *
 * It is a module of its own, apart from `pluginkit.j`, for a reason in the
 * interpreter: a `spawn` whose body calls a function value marks the whole run
 * as one in which no module function's read-only parameters are borrowed, from
 * the moment the module holding it is loaded, whether or not the spawn ever
 * runs. Grimoire imports `pluginkit.j`, so while `work` lived there every build
 * copied its arguments on every call (a 250 KB chapter with footnotes took four
 * times as long). Only a plugin that runs work in parallel imports this file,
 * and a module plugin that does so costs the build the same: loaded into
 * Grimoire it turns borrowing off for the rest of that build.
 *
 * Like the kit, the file works alone: it imports nothing but the standard
 * library, so a plugin copies it beside its copy of `pluginkit.j`.
 * @module pluginwork
 * @author mplx <jennifer@mplx.dev>
 * @license LGPL-3.0-only
 */
use os;
use json;
use task;

# One item's result: its value, or the error it threw.
def struct Done {
    index as int,
    value as string,
    kind as string,
    message as string,
    file as string,
    line as int
};

# One task's share: the items it runs, and their places.
def struct Share {
    indexes as list of int,
    items as list of json.Value
};

# Run one item, turning a throw into a value. The error is read as an `Error`
# where it is one, so a place in the book survives; any other thrown value
# keeps its kind and message.
func attempt(worker as func, context as json.Value, item as json.Value, index as int) {
    def out as Done init Done{index: $index, value: "", kind: "", message: "", file: "", line: 0};
    try {
        $out.value = $worker($context, $item);
    } catch (e) {
        $out.kind = $e.kind;
        $out.message = $e.message;
        try {
            def err as Error init $e;
            $out.file = $err.file;
            $out.line = $err.line;
        } catch (other) {
            $out.file = "";
        }
    }
    return $out;
}

func runShare(worker as func, context as json.Value, share as Share) {
    def out as list of Done;
    for (def k in 0..len($share.indexes)) {
        $out[] = attempt($worker, $context, $share.items[$k], $share.indexes[$k]);
    }
    return $out;
}

/**
 * Run `worker(context, item)` for every item, up to `jobs` at a time, and
 * return the results in item order.
 *
 * Item `i` goes to task `i % n`. Every item runs; then the first one that
 * threw, in item order, is thrown again with its kind, message and place, so
 * the failure reported is the first in the book whichever finished first. The
 * worker is a top-level function taking a `json.Value` context and a
 * `json.Value` item and returning a string.
 * @param jobs {int} tasks at once; 0 is one per CPU
 * @param worker {func} the function to run
 * @param context {json.Value} what every call is given
 * @param items {list of json.Value} one per call
 * @return {list of string} what each call returned
 * @throws {Error} the first failure in item order
 */
export func work(jobs as int, worker as func, context as json.Value, items as list of json.Value) {
    def count as int init len($items);
    def values as list of string;
    if ($count == 0) {
        return $values;
    }
    def n as int init $jobs;
    if ($n < 1) {
        $n = os.NCPU;
    }
    if ($n > $count) {
        $n = $count;
    }
    def shares as list of Share;
    for (def w in 0..$n) {
        $shares[] = Share{indexes: [], items: []};
    }
    for (def i in 0..$count) {
        def s as Share init $shares[$i % $n];
        $s.indexes[] = $i;
        $s.items[] = $items[$i];
        $shares[$i % $n] = $s;
        $values[] = "";
    }
    def tasks as list of task of list of Done;
    for (def share in $shares) {
        $tasks[] = spawn {
            return runShare($worker, $context, $share);
        };
    }
    def failures as list of Done;
    for (def i in 0..$count) {
        $failures[] = Done{index: -1, value: "", kind: "", message: "", file: "", line: 0};
    }
    for (def t in $tasks) {
        for (def d in task.wait($t)) {
            $values[$d.index] = $d.value;
            if ($d.kind != "") {
                $failures[$d.index] = $d;
            }
        }
    }
    for (def f in $failures) {
        if ($f.index >= 0) {
            throw Error{kind: $f.kind, message: $f.message, file: $f.file, line: $f.line, col: 0};
        }
    }
    return $values;
}
