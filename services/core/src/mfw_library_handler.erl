-module(mfw_library_handler).

-behaviour(mfw_handler).

-export([handle/3]).

-spec handle(atom(), cowboy_req:req(), mfw_auth:session()) -> mfw_handler:result().
handle(progress_list, Request, Session) ->
    {ok, mfw_library:progress_page(Session, Request)};
handle(progress, Request, Session) ->
    {ok, mfw_library:progress(Session, binding(slug, Request))};
handle(save_progress, Request, Session) ->
    Input = mfw_input:body(Request, #{<<"chapterId">> => {string, 64},
        <<"blockId">> => {string, 64}, <<"percent">> => {int, 0, 100},
        <<"readAt">> => {string, 40}}),
    {ok, mfw_library:save_progress(Session, binding(slug, Request), Input)};
handle(history, Request, Session) ->
    {ok, mfw_library:history_page(Session, Request)};
handle(favorites, Request, Session) ->
    {ok, mfw_library:favorites_page(Session, Request)};
handle(favorite, Request, Session) ->
    {ok, #{favorite => mfw_library:favorite(Session, binding(slug, Request))}};
handle(add_favorite, Request, Session) ->
    done(mfw_library:add_favorite(Session, binding(slug, Request)));
handle(remove_favorite, Request, Session) ->
    done(mfw_library:remove_favorite(Session, binding(slug, Request)));
handle(bookmarks, Request, Session) ->
    {ok, mfw_library:bookmarks_page(Session, binding(slug, Request), Request)};
handle(add_bookmark, Request, Session) ->
    done(mfw_library:add_bookmark(Session, binding(slug, Request), binding(chapter, Request),
        binding(block, Request)));
handle(remove_bookmark, Request, Session) ->
    done(mfw_library:remove_bookmark(Session, binding(slug, Request), binding(chapter, Request),
        binding(block, Request)));
handle(lists, Request, Session) ->
    {ok, mfw_lists:page(Session, Request)};
handle(create_list, Request, Session) ->
    {created, mfw_lists:create(Session, list_input(Request))};
handle(update_list, Request, Session) ->
    {ok, mfw_lists:update(Session, binding(list, Request), list_input(Request))};
handle(delete_list, Request, Session) ->
    done(mfw_lists:delete(Session, binding(list, Request)));
handle(list_books, Request, Session) ->
    {ok, mfw_lists:books(Session, binding(list, Request), Request)};
handle(add_to_list, Request, Session) ->
    done(mfw_lists:add(Session, binding(list, Request), binding(slug, Request)));
handle(remove_from_list, Request, Session) ->
    done(mfw_lists:remove(Session, binding(list, Request), binding(slug, Request)));
handle(shared_list, Request, Session) ->
    {ok, mfw_lists:shared(Session, binding(list, Request))}.

list_input(Request) ->
    mfw_input:body(Request, #{<<"name">> => {text, 1, 80}, <<"public">> => boolean}).

binding(Name, Request) ->
    cowboy_req:binding(Name, Request).

done(ok) ->
    no_content.
