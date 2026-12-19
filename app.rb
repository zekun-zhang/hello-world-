require 'sinatra'
require 'sinatra/json'
require 'json'

set :port, 8080
set :bind, ENV.fetch('BIND', '127.0.0.1') # set BIND=0.0.0.0 explicitly to expose

MAX_TODO_LENGTH = 500
MAX_TODOS = 1000
LOCK = Mutex.new

helpers do
  def json_error(status, message)
    halt status, json(error: message)
  end
end

# In-memory todo store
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
  json $todos
end

post '/api/todos' do
  # Require a JSON content type: blocks cross-site form/text-plain POSTs (CSRF)
  json_error 415, 'Content-Type must be application/json' unless request.media_type == 'application/json'

  data = begin
    JSON.parse(request.body.read)
  rescue JSON::ParserError
    json_error 400, 'Invalid JSON'
  end
  json_error 400, 'Body must be a JSON object' unless data.is_a?(Hash)

  text = data['text']
  json_error 422, 'text must be a string' unless text.is_a?(String)
  text = text.strip
  json_error 422, 'text must not be empty' if text.empty?
  json_error 422, "text must be at most #{MAX_TODO_LENGTH} characters" if text.length > MAX_TODO_LENGTH

  todo = LOCK.synchronize do
    json_error 409, 'Todo limit reached' if $todos.size >= MAX_TODOS
    t = { id: $next_id, text: text, done: false, created_at: Time.now.to_s }
    $next_id += 1
    $todos << t
    t
  end
  status 201
  json todo
end

patch '/api/todos/:id' do
  todo = LOCK.synchronize do
    t = $todos.find { |x| x[:id] == params[:id].to_i }
    t[:done] = !t[:done] if t
    t
  end
  json_error 404, 'Not found' unless todo
  json todo
end

delete '/api/todos/:id' do
  removed = LOCK.synchronize { $todos.reject! { |t| t[:id] == params[:id].to_i } }
  json_error 404, 'Not found' unless removed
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
