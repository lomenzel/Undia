{ ... }:
{
  meta = {
    name = "my-undia-app";
    title = "My Undia App";
    description = "An application built with Undia";
    version = "0.1.0";
  };

  init =
    { ... }:
    {
      state = {
        count = 0;
      };
      effect = { config, ... }: config.Effects.noop;
    };

  reactive =
    { state, config, ... }:
    let
      inherit (config.UI)
        Button
        ColumnLayout
        Page
        Text
        ;
    in
    {
      view =
        Page
          {
            id = "home";
            title = "My Undia App";
          }
          (ColumnLayout [
            (Text { variant = "title"; } "Hello from Undia!")
            (Text "Clicked ${builtins.toString state.count} times.")
            (Button {
              label = "Click me";
              kind = "primary";
              onClick = {
                state = state // {
                  count = state.count + 1;
                };
                effect = config.Effects.noop;
              };
            })
          ]);

      subscriptions = [ ];
    };
}
