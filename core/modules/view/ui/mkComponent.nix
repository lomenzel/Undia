{ lib }:
# Builds a component constructor. The call shape is decided by `primary`:
#
#   primary ? <type>   comp "value"  |  comp { options... } "value"   (Text, RowLayout)
#   primary ? null     comp { options... }                            (Button)
#
# `options` is the full schema of what the caller may pass: a bare type, or
# { type; description?; default? }. Unknown keys are always rejected, even for
# components with a primary. The channel functions are always called as
# (primary, options): `primary` is null when the component has no positional
# argument, so an options-only component reads its input as `toProps = _: opts: ...`.
# toProps/toHandlers split the input into plain data (props) and closures
# (handlers); targets keep handlers alive and hand QML ids.
{
  name,
  primary ? null,
  options ? { },
  toProps,
  toHandlers ? (_: _: { }),
  toChildren ? (_: _: [ ]),
}:
let
  fail = msg: throw "UI.${name}: ${msg}";

  # an option is given as a type, or as { type; description?; default? }
  asOption = opt: if builtins.isAttrs opt && opt ? type then opt else { type = opt; };
  optType = opt: (asOption opt).type;

  checked =
    type: value: if type.check value then value else fail "value should be ${type.description}";

  # what a target's dispatch() accepts: a function, or a { state, effect } record.
  # checks without evaluating, so transition records stay lazy
  handlerShape = v: builtins.isFunction v || (builtins.isAttrs v && v ? state);

  # the caller's attrs against the declared schema: no unknown keys, defaults filled in
  checkOpts =
    opts:
    let
      known = builtins.attrNames options;
      hasDefault = n: (asOption options.${n}) ? default;
      unknown = builtins.attrNames (builtins.removeAttrs opts known);
      # `opts ? n` would test the literal name "n": dynamic membership needs hasAttr
      missing = builtins.filter (n: !(builtins.hasAttr n opts) && !(hasDefault n)) known;
      defaults = builtins.listToAttrs (
        builtins.map (n: {
          name = n;
          value = options.${n}.default;
        }) (builtins.filter hasDefault known)
      );
    in
    if unknown != [ ] then
      fail "unknown options: ${lib.concatStringsSep ", " unknown}"
    else if missing != [ ] then
      fail "missing options: ${lib.concatStringsSep ", " missing}"
    else
      lib.mapAttrs (n: value: checked (optType options.${n}) value) (defaults // opts);

  # opts: validated caller attrs. primaryValue: the positional argument, if any.
  mkNode =
    opts: primaryValue:
    let
      # null is the marker for "this component has no primary argument"
      primaryArg = if primary == null then null else checked primary primaryValue;
      # null means "not provided" (an option defaulted to null): dropped, not handed on
      handlers = lib.filterAttrs (_: v: v != null) (toHandlers primaryArg opts);
      handlerNames = builtins.attrNames handlers;
      # the two to* functions are the only channels: nothing reaches props implicitly
      props = lib.filterAttrs (_: v: v != null) (toProps primaryArg opts);
      overlap = lib.intersectLists (builtins.attrNames props) handlerNames;
      # a closure in props means toProps swallowed something that belongs in toHandlers
      strayProps = builtins.filter (n: !(builtins.hasAttr n handlers) && handlerShape props.${n}) (
        builtins.attrNames props
      );
      badHandlers = builtins.filter (n: !(handlerShape handlers.${n})) handlerNames;
      # supplied options that reach neither channel are silently lost: error
      dropped = builtins.filter (
        n: opts.${n} != null && !(builtins.hasAttr n props) && !(builtins.hasAttr n handlers)
      ) (builtins.attrNames opts);
    in
    builtins.addErrorContext "while calling the ${name} component" (
      if overlap != [ ] then
        fail "toProps and toHandlers both produce: ${lib.concatStringsSep ", " overlap}"
      else if badHandlers != [ ] then
        fail "handlers must be a function or a {{ state, effect }} record: ${lib.concatStringsSep ", " badHandlers}"
      else if strayProps != [ ] then
        fail "props must be plain data, ${lib.concatStringsSep ", " strayProps} belongs in toHandlers"
      else if dropped != [ ] then
        fail "options routed by neither toProps nor toHandlers: ${lib.concatStringsSep ", " dropped}"
      else
        {
          component = name;
          inherit props handlers;
          children = toChildren primaryArg opts;
        }
    );
in
builtins.addErrorContext "while calling the ${name} component" (
  if primary == null then
    arg:
    if builtins.isAttrs arg then
      mkNode (checkOpts arg) null
    else
      fail "${name} takes no positional argument, pass its options as an attrset"
  else
    first:
    if builtins.isAttrs first then
      # options first, then the primary value: comp { ... } value
      primaryValue: mkNode (checkOpts first) primaryValue
    else
      mkNode (checkOpts { }) first
)
