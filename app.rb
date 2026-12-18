require 'sinatra'
require 'sinatra/json'
require 'json'

set :port, 8080
set :bind, '0.0.0.0'

TODO_MAX_LENGTH = 500

# In-memory todo store protected by a mutex for thread safety
TODOS_MUTEX = Mutex.new
$todos = []
$next_id = 1

# Pages
get '/' do
  erb :home, layout: :layout
end

get '/about' do
  erb :about, layout: :layout
end

get '/contact' do
  erb :contact, layout: :layout
end

# API endpoints
get '/api/todos' do
  TODOS_MUTEX.synchronize { json $todos.dup }
end

post '/api/todos' do
  data = begin
    JSON.parse(request.body.read)
  rescue JSON::ParserError
    halt 400, json(error: 'Invalid JSON')
  end

  text = data['text']
  unless text.is_a?(String) && !text.strip.empty?
    halt 422, json(error: 'text is required and must be a non-empty string')
  end
  if text.length > TODO_MAX_LENGTH
    halt 422, json(error: "text must be #{TODO_MAX_LENGTH} characters or fewer")
  end

  todo = TODOS_MUTEX.synchronize do
    t = { id: $next_id, text: text.strip, done: false, created_at: Time.now.to_s }
    $next_id += 1
    $todos << t
    t.dup
  end
  status 201
  json todo
end

patch '/api/todos/:id' do
  todo = TODOS_MUTEX.synchronize do
    t = $todos.find { |t| t[:id] == params[:id].to_i }
    t[:done] = !t[:done] if t
    t&.dup
  end
  halt 404, json(error: 'Not found') unless todo
  json todo
end

delete '/api/todos/:id' do
  id = params[:id].to_i
  found = TODOS_MUTEX.synchronize do
    before = $todos.size
    $todos.reject! { |t| t[:id] == id }
    $todos.size < before
  end
  halt 404, json(error: 'Not found') unless found
  json success: true
end

get '/api/stats' do
  TODOS_MUTEX.synchronize do
    json(
      total: $todos.size,
      done: $todos.count { |t| t[:done] },
      pending: $todos.count { |t| !t[:done] },
      server_time: Time.now.to_s
    )
  end
end
