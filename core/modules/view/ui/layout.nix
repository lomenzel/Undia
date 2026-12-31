# modules/view/ui/layout.nix
{
  lib,
  undiaTypes,
  undiaRegistry,
}:
let
  inherit (lib) types;
  componentImpl = (import ./component.nix { inherit lib undiaTypes undiaRegistry; }).component;
  component = args: componentImpl (args // { file = ./layout.nix; });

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
  components = {
    RowLayout = component {
      name = "RowLayout";
      description = "Row layout for children.";
      primary = types.listOf types.attrs; # nodes
      primaryDescription = "Child nodes laid out horizontally.";
      primaryName = "children";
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

    ColumnLayout = component {
      name = "ColumnLayout";
      description = "Column layout for children.";
      primary = types.listOf types.attrs; # nodes
      primaryDescription = "Child nodes laid out vertically.";
      primaryName = "children";
      options = {
        spacing = spacingOption "medium";
      };
      toProps = _: { spacing, ... }: { inherit spacing; };
      toChildren = children: _: children;
    };

    # A titled group of content on its own surface.
    Card = component {
      name = "Card";
      description = "Titled group of content on a surface.";
      primary = types.listOf types.attrs; # nodes
      primaryDescription = "Child nodes displayed inside the card.";
      primaryName = "children";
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
    Section = component {
      name = "Section";
      description = "Titled section with content.";
      primary = types.listOf types.attrs; # nodes
      primaryDescription = "Child nodes displayed inside the section.";
      primaryName = "children";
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
    Form = component {
      name = "Form";
      description = "Groups related input fields.";
      primary = types.listOf types.attrs; # nodes
      primaryDescription = "Child input fields and layout nodes.";
      primaryName = "children";
      toProps = _: _: { };
      toChildren = children: _: children;
    };

    Separator = component {
      name = "Separator";
      description = "Visual separator.";
      toProps = _: _: { };
    };

    Page = component {
      name = "Page";
      description = "Top-level page with navigation metadata.";
      primary = types.attrs;
      primaryDescription = "Content displayed by the page.";
      primaryName = "page";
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
          type = undiaTypes.transition;
          default = null;
          description = "Optional back-button transition in the page header.";
        };
      };
      toProps = _: { id, title, ... }: { inherit id title; };
      toHandlers = _: { onBack, ... }: { inherit onBack; };
      toChildren = child: _: [ child ];
    };

    PageStack = component {
      name = "PageStack";
      description = "Stack of pages with an active page.";
      primary = types.listOf types.attrs;
      primaryDescription = "Child pages in the stack.";
      primaryName = "children";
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
