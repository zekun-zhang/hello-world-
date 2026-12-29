require 'sinatra'
require 'sinatra/json'
require 'json'

set :port, 8080
set :bind, ENV.fetch('BIND', '0.0.0.0')

MAX_TODO_LENGTH = 500
MAX_TODOS = 1000
MAX_BODY_BYTES = 10_000

# In-memory todo store
$todos = []
$next_id = 1
TODO_LOCK = Mutex.new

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
  raw = request.body.read(MAX_BODY_BYTES + 1).to_s
  halt 413, json(error: 'Request too large') if raw.bytesize > MAX_BODY_BYTES

  data = begin
    JSON.parse(raw)
  rescue JSON::ParserError
    halt 400, json(error: 'Invalid JSON')
  end
  halt 400, json(error: 'Body must be a JSON object') unless data.is_a?(Hash)

  text = data['text']
  halt 400, json(error: 'text must be a string') unless text.is_a?(String)
  text = text.strip
  halt 400, json(error: 'text is required') if text.empty?
  halt 400, json(error: "text must be at most #{MAX_TODO_LENGTH} characters") if text.length > MAX_TODO_LENGTH

  todo = TODO_LOCK.synchronize do
    halt 422, json(error: 'Todo limit reached') if $todos.size >= MAX_TODOS
    t = { id: $next_id, text: text, done: false, created_at: Time.now.to_s }
    $next_id += 1
    $todos << t
    t
  end
  status 201
  json todo
end

patch '/api/todos/:id' do
  todo = TODO_LOCK.synchronize do
    t = $todos.find { |x| x[:id] == params[:id].to_i }
    t[:done] = !t[:done] if t
    t
  end
  halt 404, json(error: 'Not found') unless todo
  json todo
end

delete '/api/todos/:id' do
  removed = TODO_LOCK.synchronize { $todos.reject! { |t| t[:id] == params[:id].to_i } }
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
