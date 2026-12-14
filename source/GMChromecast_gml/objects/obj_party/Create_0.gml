/// The party game on the phone: choose the number of players, then pass the phone around.
/// Only the cards of the player who said "I am RED" are on the screen; the map is on the TV.
game = undefined;
covered = true;     // nobody sees cards until the next player has the phone
chosen = -1;
begin_game = function(_count)
{
    game = party_new(_count);
    covered = true;
    chosen = -1;
    obj_tv_app.show_state(party_public(game));
};
play = function()
{
    party_play(game, chosen);
    covered = true;
    chosen = -1;
    obj_tv_app.show_state(party_public(game));
};
