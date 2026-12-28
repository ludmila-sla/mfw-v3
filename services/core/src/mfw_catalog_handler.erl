-module(mfw_catalog_handler).

-behaviour(mfw_handler).

-export([handle/3]).

-spec handle(atom(), cowboy_req:req(), mfw_auth:session()) -> mfw_handler:result().
handle(books, Request, Session) ->
    Filters = lists:foldl(fun({Name, Field}, Acc) ->
        case mfw_input:query(Request, Name, 50) of
            undefined -> Acc;
            Value -> Acc#{Field => Value}
        end
    end, mfw_books:listing(Session), [{<<"category">>, <<"category">>}]),
    ByAuthor = by_author(mfw_input:query(Request, <<"author">>, 40), Filters),
    Filtered = mfw_search:filter(mfw_input:query(Request, <<"q">>, 400), ByAuthor),
    {Books, Next} = mfw_page:run(<<"books">>, Filtered, <<"publishedAt">>, Request),
    {ok, #{items => mfw_books:summaries(Books), nextCursor => Next}};
handle(book, Request, Session) ->
    Book = mfw_books:visible(cowboy_req:binding(slug, Request), Session),
    Chapters = [summary(Id, Published)
        || #{<<"_id">> := Id, <<"published">> := Published} <- mfw_books:chapters(Book)],
    {ok, mfw_books:view(Book, Chapters)};
handle(chapter, Request, Session) ->
    Book = mfw_books:visible(cowboy_req:binding(slug, Request), Session),
    case mfw_books:chapter(Book, cowboy_req:binding(chapter, Request)) of
        #{<<"_id">> := Id, <<"published">> := #{<<"blocks">> := Blocks} = Published} ->
            {ok, (summary(Id, Published))#{blocks => Blocks}};
        _ ->
            {error, not_found}
    end;
handle(ads, Request, Session) ->
    Show = case mfw_input:query(Request, <<"placement">>, 10) of
        <<"search">> ->
            mfw_ads:search(Session);
        <<"reader">> ->
            mfw_ads:reader(required(Request, <<"book">>), required(Request, <<"chapter">>), Session);
        _ ->
            mfw_reply:stop(validation_failed)
    end,
    {ok, #{show => Show}};
handle(categories, _Request, _Session) ->
    {ok, #{items => mfw_categories:all()}}.

required(Request, Name) ->
    case mfw_input:query(Request, Name, 100) of
        undefined -> mfw_reply:stop(validation_failed);
        Value -> Value
    end.

by_author(undefined, Filters) ->
    Filters;
by_author(Username, Filters) ->
    Id =
        case mfw_users:by_username(Username) of
            undefined -> <<>>;
            #{<<"_id">> := Found} -> Found
        end,
    Filters#{<<"authorId">> => Id}.

summary(Id, #{<<"title">> := Title, <<"minutes">> := Minutes, <<"blocks">> := Blocks}) ->
    #{id => Id, title => Title, minutes => Minutes,
        blockIds => [BlockId || #{<<"id">> := BlockId} <- Blocks]}.
