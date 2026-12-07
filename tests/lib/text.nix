# Functions on lists, strings and text, for the tests.
let
  sorted = builtins.sort builtins.lessThan;

  # A list in an order that holds for any values that print as JSON, which
  # is how lists of lists and sets are compared.
  normalised = list: builtins.sort (a: b: builtins.toJSON a < builtins.toJSON b) list;

  setOf =
    list:
    builtins.listToAttrs (
      map (name: {
        inherit name;
        value = true;
      }) list
    );

  hasPrefix = prefix: text: builtins.substring 0 (builtins.stringLength prefix) text == prefix;

  hasSuffix =
    suffix: text:
    let
      size = builtins.stringLength text;
      length = builtins.stringLength suffix;
    in
    size >= length && builtins.substring (size - length) length text == suffix;

  # The first count elements of a list, or all of them where it has fewer.
  take =
    count: list:
    builtins.genList (builtins.elemAt list) (
      if builtins.length list < count then builtins.length list else count
    );

  # The elements of a list after its first count, or none where it has no
  # more.
  drop =
    count: list:
    builtins.genList (offset: builtins.elemAt list (count + offset)) (
      if builtins.length list < count then 0 else builtins.length list - count
    );

  # The elements of a list from the first that does not satisfy the
  # predicate.
  dropWhile =
    predicate: list:
    let
      held = builtins.filter (index: !(predicate (builtins.elemAt list index))) (
        builtins.genList (index: index) (builtins.length list)
      );
    in
    if held == [ ] then
      [ ]
    else
      builtins.genList (offset: builtins.elemAt list (builtins.head held + offset)) (
        builtins.length list - builtins.head held
      );

  # The elements of a list before the first that does not satisfy the
  # predicate.
  takeWhile =
    predicate: list:
    take (builtins.length list - builtins.length (dropWhile predicate list)) list;

  # The values of a list, each once, sorted.
  unique = list: builtins.attrNames (setOf list);

  # The values of a list, each once, in the order they first appear.
  firstOccurrences =
    list:
    builtins.foldl' (
      kept: item: if builtins.elem item kept then kept else kept ++ [ item ]
    ) [ ] list;

  hasInfix = infix: text: builtins.length (builtins.split (escapeRegex infix) text) > 1;

  # The text after the first occurrence of a non-empty needle, or null where
  # the text has none.
  textAfter =
    needle: text:
    let
      before = builtins.head (builtins.split (escapeRegex needle) text);
    in
    if before == text then
      null
    else
      builtins.substring (builtins.stringLength before + builtins.stringLength needle) (-1) text;

  escapeRegex =
    text:
    builtins.replaceStrings
      [ "\\" "." "+" "*" "?" "(" ")" "[" "]" "{" "}" "|" "^" "$" ]
      [ "\\\\" "\\." "\\+" "\\*" "\\?" "\\(" "\\)" "\\[" "\\]" "\\{" "\\}" "\\|" "\\^" "\\$" ]
      text;

  # The words of a text, which are separated by ASCII white space, and its
  # lines, which are separated by newlines, the last not followed by one.
  words =
    text:
    builtins.filter (word: word != "") (
      builtins.filter builtins.isString (builtins.split "[ \t\n\r]+" text)
    );

  strip =
    text:
    let
      parts = builtins.match "[ \t\n\r]*(.*[^ \t\n\r])?[ \t\n\r]*" text;
    in
    if parts == null || builtins.head parts == null then "" else builtins.head parts;

  lines =
    text:
    let
      parts = builtins.filter builtins.isString (builtins.split "\n" text);
      count = builtins.length parts;
    in
    if count > 0 && builtins.elemAt parts (count - 1) == "" then
      builtins.genList (builtins.elemAt parts) (count - 1)
    else
      parts;

  # What a script runs: the first word of each of its lines, which for a
  # line continuing a command is an argument.
  commandsOf =
    script:
    builtins.concatMap (
      line:
      let
        found = words line;
      in
      if found == [ ] then [ ] else [ (builtins.head found) ]
    ) (lines script);

  # The text between each pair of matches of a separator, a regular
  # expression: the parts of the text at its odd positions.
  betweenPairs =
    separator: text:
    let
      parts = builtins.filter builtins.isString (builtins.split separator text);
    in
    builtins.concatLists (
      builtins.genList (
        index: if index - index / 2 * 2 == 1 then [ (builtins.elemAt parts index) ] else [ ]
      ) (builtins.length parts)
    );

  # The text between each pair of kaem's escaped quotes, which a -D hands a
  # compiler, or a replace writes into a source, as a C string literal.
  cStrings = betweenPairs "\\\\\"";
in
{
  inherit
    sorted
    normalised
    setOf
    hasPrefix
    hasSuffix
    hasInfix
    take
    drop
    dropWhile
    takeWhile
    unique
    firstOccurrences
    textAfter
    words
    strip
    lines
    commandsOf
    betweenPairs
    cStrings
    ;
}
