-module(mfw_activity_handler).

-behaviour(mfw_handler).

-export([handle/3]).

-spec handle(atom(), cowboy_req:req(), mfw_auth:session()) -> mfw_handler:result().
handle(notifications, Request, Session) ->
    {ok, mfw_notifications:page(Session, Request)};
handle(read_notifications, _Request, Session) ->
    done(mfw_notifications:read_all(Session));
handle(preferences, _Request, Session) ->
    {ok, mfw_notifications:preferences(Session)};
handle(set_preferences, Request, Session) ->
    Preferences = mfw_input:body(Request, maps:from_keys(
        [<<"followers">>, <<"comments">>, <<"likes">>, <<"chapters">>, <<"books">>], boolean)),
    done(mfw_notifications:set_preferences(Session, Preferences));
handle(feed, Request, Session) ->
    {ok, mfw_feed:page(Session, Request)};
handle(rating, Request, Session) ->
    {ok, mfw_ratings:get(Session, slug(Request))};
handle(rate, Request, Session) ->
    #{<<"stars">> := Stars} = mfw_input:body(Request, #{<<"stars">> => {int, 1, 5}}),
    done(mfw_ratings:set(Session, slug(Request), Stars));
handle(unrate, Request, Session) ->
    done(mfw_ratings:remove(Session, slug(Request))).

slug(Request) ->
    cowboy_req:binding(slug, Request).

done(ok) ->
    no_content.
