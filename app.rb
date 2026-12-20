require 'sinatra'
require 'sinatra/json'
require 'json'

set :port, 8080
set :bind, ENV.fetch('BIND', '127.0.0.1')

# In-memory todo store (guarded by a mutex: the server may be multi-threaded)
$todos = []
$next_id = 1
$todo_lock = Mutex.new

MAX_TODO_LENGTH = 500
MAX_BODY_BYTES = 10_000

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
  json $todos
end

post '/api/todos' do
  halt 413, json(error: 'Request body too large') if request.content_length.to_i > MAX_BODY_BYTES

  begin
    data = JSON.parse(request.body.read(MAX_BODY_BYTES + 1).to_s)
  rescue JSON::ParserError
    halt 400, json(error: 'Invalid JSON')
  end

  text = data.is_a?(Hash) ? data['text'] : nil
  halt 422, json(error: 'text must be a string') unless text.is_a?(String)
  text = text.strip
  halt 422, json(error: 'text must not be empty') if text.empty?
  halt 422, json(error: "text must be at most #{MAX_TODO_LENGTH} characters") if text.length > MAX_TODO_LENGTH

  todo = $todo_lock.synchronize do
    t = { id: $next_id, text: text, done: false, created_at: Time.now.to_s }
    $next_id += 1
    $todos << t
    t
  end
  status 201
  json todo
end

patch '/api/todos/:id' do
  todo = $todo_lock.synchronize do
    t = $todos.find { |x| x[:id] == params[:id].to_i }
    t[:done] = !t[:done] if t
    t
  end
  halt 404, json(error: 'Not found') unless todo
  json todo
end

delete '/api/todos/:id' do
  removed = $todo_lock.synchronize { $todos.reject! { |t| t[:id] == params[:id].to_i } }
  halt 404, json(error: 'Not found') unless removed
  json success: true
end

get '/api/stats' do
  json(
    total: $todos.size,
    done: $todos.count { |t| t[:done] },
    pending: $todos.count { |t| !t[:done] },
    server_time: Time.now.to_s,
    ruby_version: RUBY_VERSION
  )
end
