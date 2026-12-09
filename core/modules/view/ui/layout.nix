# modules/view/ui/layout.nix
{
  lib,
  ...
}:
let
  inherit (lib) types;
  mkComponent = import ./mkComponent.nix { inherit lib; };

  # Semantic spacing scale: the target maps these to its own units (never pixels)
  spacingOption = default: {
    type = types.enum [
      "none"
      "small"
      "medium"
      "large"
    ];
    inherit default;
    description = "Gap between children, as a step on the target's spacing scale.";
  };
in
{
  config.UI = {

    RowLayout = mkComponent {
      name = "RowLayout";
      primary = types.listOf types.attrs; # nodes
      options = {
        spacing = spacingOption "small";
        wrap = {
          type = types.bool;
          default = false;
          description = "Flow children onto several lines when they do not fit.";
        };
        align = {
          type = types.enum [
            "start"
            "center"
            "end"
          ];
          default = "start";
          description = "Horizontal alignment of the children inside the row (not used with wrap).";
        };
      };
      toProps =
        _:
        {
          spacing,
          wrap,
          align,
          ...
        }:
        {
          inherit spacing wrap align;
        };
      toChildren = children: _: children;
    };

    ColumnLayout = mkComponent {
      name = "ColumnLayout";
      primary = types.listOf types.attrs; # nodes
      options = {
        spacing = spacingOption "medium";
      };
      toProps = _: { spacing, ... }: { inherit spacing; };
      toChildren = children: _: children;
    };

    # A titled group of content on its own surface.
    Card = mkComponent {
      name = "Card";
      primary = types.listOf types.attrs; # nodes
      options = {
        title = {
          type = types.str;
          default = "";
          description = "Heading of the card.";
        };
        subtitle = {
          type = types.str;
          default = "";
          description = "Secondary line below the heading.";
        };
      };
      toProps = _: { title, subtitle, ... }: { inherit title subtitle; };
      toChildren = children: _: children;
    };

    # A heading, a separator and the content that belongs to it.
    Section = mkComponent {
      name = "Section";
      primary = types.listOf types.attrs; # nodes
      options = {
        title = {
          type = types.str;
          default = "";
          description = "Heading of the section.";
        };
      };
      toProps = _: { title, ... }: { inherit title; };
      toChildren = children: _: children;
    };

    # Groups input fields; the target decides how labels and fields are arranged.
    Form = mkComponent {
      name = "Form";
      primary = types.listOf types.attrs; # nodes
      toProps = _: _: { };
      toChildren = children: _: children;
    };

    Separator = mkComponent {
      name = "Separator";
      toProps = _: _: { };
    };

    Page = mkComponent {
      name = "Page";
      primary = types.attrs;
      options = {
        id = {
          type = types.str;
          description = "Unique identifier matched by PageStack.activePage.";
        };
        title = {
          type = types.str;
          default = "";
          description = "Optional header title for the page.";
        };
        onBack = {
          type = types.raw;
          default = null;
          description = "Optional back-button transition in the page header.";
        };
      };
      toProps = _: { id, title, ... }: { inherit id title; };
      toHandlers = _: { onBack, ... }: { inherit onBack; };
      toChildren = child: _: [ child ];
    };

    PageStack = mkComponent {
      name = "PageStack";
      primary = types.listOf types.attrs;
      options = {
        activePage = {
          type = types.str;
          default = "";
          description = "The id of the currently visible child Page.";
        };
      };
      toProps = _: { activePage, ... }: { inherit activePage; };
      toChildren = children: _: children;
    };
  };
}
