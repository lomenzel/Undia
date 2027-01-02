{ lib, ... }: {
  meta = {
    name = "counter";
    title = "Counter Demo";
    description = "A simple counter application demonstrating the use of the undia framework.";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ lomenzel ];
    author.name = lib.maintainers.lomenzel.name;
  };

  init = { flags, target, ... }: {
    state = {
      counter = 2;
      draft = "";
      edits = [ ];
    };
    effect = { config, ... }: config.Effects.noop;
  };

  reactive =
    { state, config, ... }:
    let
      inherit (config.UI)
        Button
        Card
        ColumnLayout
        Message
        Page
        RowLayout
        Section
        Text
        TextField
        ;

      isInt = str: (builtins.tryEval (lib.toIntBase10 str)).success;
      isIntDraft = str: str == "" || str == "-" || isInt str;

      # every transition writes a new state and a noop effect; only the state differs
      go = newState: {
        state = newState;
        effect = config.Effects.noop;
      };
    in
    {
      view =
        Page
          ({
            id = "counter";
            title = "Counter Demo";
          })
          (ColumnLayout ([
            (Section
              ({
                title = "Counter";
              })
              [
                (Text {
                  variant = "title";
                } (builtins.toString state.counter))

                (TextField ({
                  label = "Set to value";
                  placeholder = "Enter a number";
                  value = state.draft;
                  onChange =
                    newText:
                    go (
                      if isIntDraft newText then
                        state // { draft = newText; }
                      else
                        state // { edits = state.edits ++ [ ("Invalid input: " + newText) ]; }
                    );
                  onSubmit =
                    text:
                    go (
                      if isInt text then
                        (
                          state
                          // {
                            counter = lib.toIntBase10 text;
                            draft = "";
                          }
                        )
                      else
                        state
                    );
                }))

                (RowLayout ([
                  (Button ({
                    label = "Increment";
                    kind = "primary";
                    onClick = go (state // { counter = state.counter + 1; });
                  }))
                  (Button ({
                    label = "Decrement";
                    onClick = go (state // { counter = state.counter - 1; });
                  }))
                  (
                    if state.counter == 0 then
                      Button ({
                        label = "Jumpstart to 43";
                        onClick = go (state // { counter = 43; });
                      })
                    else
                      Button ({
                        label = "Reset";
                        onClick = go (state // { counter = 0; });
                      })
                  )
                ]))
              ]
            )

            (Card
              ({
                title = "Input log";
                subtitle = "Invalid inputs: " + builtins.toString (builtins.length state.edits);
              })
              [
                (
                  if state.edits == [ ] then
                    Text {
                      variant = "caption";
                    } "No invalid input yet."
                  else
                    Message ({
                      kind = "warning";
                      # show all invalid attempts, newest first (builtins has no last)
                      text = lib.concatStringsSep "\n" (lib.reverseList state.edits);
                    })
                )
              ]
            )
          ]));
      subscriptions = [ ];
    };

}
