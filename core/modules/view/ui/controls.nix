# modules/view/ui/controls.nix
{
  lib,
  config,
  ...
}:
let
  inherit (lib) types;
  mkComponent = import ./mkComponent.nix { inherit lib; };

  labelOptions = {
    label = {
      type = types.str;
      default = "";
      description = "Label shown with the control.";
    };
    valueLabel = {
      type = types.str;
      default = "";
      description = "Text describing the current value, shown next to the label.";
    };
  };
in
{
  config.UI = {

    Button = mkComponent {
      name = "Button";
      # no primary: the caller's attrs are the input, described by options
      options = {
        label = {
          type = types.str;
          description = "Text shown on the button.";
        };
        kind = {
          type = types.enum [
            "default"
            "primary"
            "flat"
            "destructive"
          ];
          default = "default";
          description = "Semantic importance of the action. The target decides how it looks.";
        };
        icon = {
          type = types.str;
          default = "";
          description = "Freedesktop icon name, empty for none.";
        };
        onClick = {
          type = types.raw;
          default = null;
          description = "Transition run when the button is clicked: a function or { state, effect }.";
        };
      };
      toProps =
        _:
        {
          label,
          kind,
          icon,
          ...
        }:
        {
          inherit label kind icon;
        };
      toHandlers = _: { onClick, ... }: { inherit onClick; };
    };

    Text = mkComponent {
      name = "Text";
      primary = types.str;
      options = {
        variant = {
          type = types.enum [
            "body"
            "title"
            "subtitle"
            "caption"
            "error"
            "success"
          ];
          default = "body";
          description = "Role of the text. The target decides size, weight and color.";
        };
      };
      toProps = text: { variant, ... }: { inherit text variant; };
    };

    # Status message shown inline. Empty text means: not shown.
    Message = mkComponent {
      name = "Message";
      options = {
        kind = {
          type = types.enum [
            "info"
            "success"
            "warning"
            "error"
          ];
          default = "info";
          description = "Severity of the message.";
        };
        text = {
          type = types.str;
          default = "";
          description = "Message text. Nothing is shown when empty.";
        };
      };
      toProps = _: { kind, text, ... }: { inherit kind text; };
    };

    ProgressBar = mkComponent {
      name = "ProgressBar";
      options = {
        value = {
          type = types.number;
          default = 0;
          description = "Progress between 0 and 1.";
        };
      };
      toProps = _: { value, ... }: { inherit value; };
    };

    TextField = mkComponent {
      name = "TextField";
      options = {
        value = {
          type = types.str;
          default = "";
          description = "Current text shown in the field.";
        };
        placeholder = {
          type = types.str;
          default = "";
          description = "Placeholder text shown when the field is empty.";
        };
        label = {
          type = types.str;
          default = "";
          description = "Label shown above the field.";
        };
        onChange = {
          type = types.raw;
          default = null;
          description = "Transition run when the text is edited: newText: { state, effect }.";
        };
        onSubmit = {
          type = types.raw;
          default = null;
          description = "Transition run when Enter is pressed (onAccepted): text: { state, effect }.";
        };
      };
      toProps =
        _:
        {
          value,
          placeholder,
          label,
          ...
        }:
        {
          inherit value placeholder label;
        };
      toHandlers =
        _:
        {
          onChange,
          onSubmit,
          ...
        }:
        {
          inherit onChange onSubmit;
        };
    };

    CheckBox = mkComponent {
      name = "CheckBox";
      options = {
        label = {
          type = types.str;
          default = "";
          description = "Text shown next to the checkbox.";
        };
        checked = {
          type = types.bool;
          default = false;
          description = "Whether the checkbox is checked.";
        };
        onToggle = {
          type = types.raw;
          default = null;
          description = "Transition run when toggled: newChecked: { state, effect }.";
        };
      };
      toProps = _: { label, checked, ... }: { inherit label checked; };
      toHandlers = _: { onToggle, ... }: { inherit onToggle; };
    };

    Slider = mkComponent {
      name = "Slider";
      options = labelOptions // {
        from = {
          type = types.number;
          default = 0;
          description = "Minimum value.";
        };
        to = {
          type = types.number;
          default = 100;
          description = "Maximum value.";
        };
        stepSize = {
          type = types.number;
          default = 1;
          description = "Step increment.";
        };
        value = {
          type = types.number;
          default = 0;
          description = "Current slider value.";
        };
        onChange = {
          type = types.raw;
          default = null;
          description = "Transition run when moved: newValue: { state, effect }.";
        };
      };
      toProps =
        _:
        {
          label,
          valueLabel,
          from,
          to,
          stepSize,
          value,
          ...
        }:
        {
          inherit
            label
            valueLabel
            from
            to
            stepSize
            value
            ;
        };
      toHandlers = _: { onChange, ... }: { inherit onChange; };
    };

    RangeSlider = mkComponent {
      name = "RangeSlider";
      options = labelOptions // {
        from = {
          type = types.number;
          default = 0;
          description = "Minimum value.";
        };
        to = {
          type = types.number;
          default = 100;
          description = "Maximum value.";
        };
        stepSize = {
          type = types.number;
          default = 1;
          description = "Step increment.";
        };
        low = {
          type = types.number;
          default = 0;
          description = "Current lower handle value.";
        };
        high = {
          type = types.number;
          default = 100;
          description = "Current upper handle value.";
        };
        onChange = {
          type = types.raw;
          default = null;
          description = "Transition run when either handle moves: { low, high }: { state, effect }.";
        };
      };
      toProps =
        _:
        {
          label,
          valueLabel,
          from,
          to,
          stepSize,
          low,
          high,
          ...
        }:
        {
          inherit
            label
            valueLabel
            from
            to
            stepSize
            low
            high
            ;
        };
      toHandlers = _: { onChange, ... }: { inherit onChange; };
    };
  };
}
