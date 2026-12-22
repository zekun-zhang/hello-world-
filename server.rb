require 'webrick'

server = WEBrick::HTTPServer.new(
  Port: 8080,
  BindAddress: '127.0.0.1'
)

# Serve only index.html; a DocumentRoot of the repo dir would expose source files
index_path = File.join(File.dirname(__FILE__), 'index.html')
server.mount_proc('/') do |req, res|
  if req.path == '/' || req.path == '/index.html'
    res['Content-Type'] = 'text/html; charset=utf-8'
    res.body = File.read(index_path)
  else
    res.status = 404
    res.body = 'Not found'
  end
end

trap('INT') { server.shutdown }
trap('TERM') { server.shutdown }

server.start
