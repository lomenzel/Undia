# modules/view/ui/controls.nix
{
  lib,
  undiaTypes,
  undiaRegistry,
}:
let
  inherit (lib) types;
  componentImpl = (import ./component.nix { inherit lib undiaTypes undiaRegistry; }).component;
  component = args: componentImpl (args // { file = ./controls.nix; });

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
  components = {
    Button = component {
      name = "Button";
      description = "Push button that triggers a transition.";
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
        enabled = {
          type = types.bool;
          default = true;
          description = "Whether the button accepts clicks.";
        };
        onClick = {
          type = undiaTypes.transition;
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
          enabled,
          ...
        }:
        {
          inherit
            label
            kind
            icon
            enabled
            ;
        };
      toHandlers = _: { onClick, ... }: { inherit onClick; };
    };

    Text = component {
      name = "Text";
      description = "Text with a semantic variant.";
      primary = types.str;
      primaryDescription = "Text content to display.";
      primaryName = "text";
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
    Message = component {
      name = "Message";
      description = "Inline status message.";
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

    ProgressBar = component {
      name = "ProgressBar";
      description = "Progress indicator with a value between 0 and 1.";
      options = {
        value = {
          type = types.number;
          default = 0;
          description = "Progress between 0 and 1.";
        };
      };
      toProps = _: { value, ... }: { inherit value; };
    };

    TextField = component {
      name = "TextField";
      description = "Single-line text input.";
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
        enabled = {
          type = types.bool;
          default = true;
          description = "Whether the field accepts editing.";
        };
        onChange = {
          type = undiaTypes.transition;
          default = null;
          description = "Transition run when the text is edited: newText: { state, effect }.";
        };
        onSubmit = {
          type = undiaTypes.transition;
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
          enabled,
          ...
        }:
        {
          inherit
            value
            placeholder
            label
            enabled
            ;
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

    CheckBox = component {
      name = "CheckBox";
      description = "Boolean checkbox.";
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
        enabled = {
          type = types.bool;
          default = true;
          description = "Whether the checkbox accepts toggling.";
        };
        onToggle = {
          type = undiaTypes.transition;
          default = null;
          description = "Transition run when toggled: newChecked: { state, effect }.";
        };
      };
      toProps =
        _:
        {
          label,
          checked,
          enabled,
          ...
        }:
        {
          inherit label checked enabled;
        };
      toHandlers = _: { onToggle, ... }: { inherit onToggle; };
    };

    Slider = component {
      name = "Slider";
      description = "Single-value slider.";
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
        enabled = {
          type = types.bool;
          default = true;
          description = "Whether the slider accepts input.";
        };
        onChange = {
          type = undiaTypes.transition;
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
          enabled,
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
            enabled
            ;
        };
      toHandlers = _: { onChange, ... }: { inherit onChange; };
    };

    RangeSlider = component {
      name = "RangeSlider";
      description = "Slider with lower and upper handles.";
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
        enabled = {
          type = types.bool;
          default = true;
          description = "Whether the slider accepts input.";
        };
        onChange = {
          type = undiaTypes.transition;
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
          enabled,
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
            enabled
            ;
        };
      toHandlers = _: { onChange, ... }: { inherit onChange; };
    };
  };
}
