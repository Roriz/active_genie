# frozen_string_literal: true

require 'digest'
require 'openssl'
require 'time'
require 'uri'

module ActiveGenie
  module Providers
    # Pure-Ruby AWS Signature Version 4 request signer using stdlib OpenSSL and Digest.
    # Avoids pulling aws-sdk-* gems into user bundles.
    module AwsSigv4
      ALGORITHM = 'AWS4-HMAC-SHA256'

      module_function

      def sign(**options)
        Signer.new(options).headers
      end

      # Non-S3 AWS services require double-encoding path segments (so `%3A` becomes `%253A`).
      def canonical_uri(path)
        return '/' if path.nil? || path.empty?

        path.split('/', -1).map { |segment| sigv4_encode(segment) }.join('/')
      end

      def canonical_query(query)
        return '' if query.nil? || query.empty?

        URI.decode_www_form(query)
           .map { |k, v| [sigv4_encode(k), sigv4_encode(v)] }
           .sort
           .map { |k, v| "#{k}=#{v}" }
           .join('&')
      end

      def sigv4_encode(str)
        str.b.gsub(/[^A-Za-z0-9\-_.~]/) { |c| format('%%%02X', c.ord) }
      end

      class Signer
        CONTENT_TYPE = 'application/json'

        def initialize(options)
          @uri = URI(options.fetch(:url))
          @body = options.fetch(:body).to_s
          @region = options.fetch(:region)
          @service = options.fetch(:service)
          @credentials = options.fetch(:credentials)
          @method = options.fetch(:method, 'POST').to_s.upcase
          @now = options.fetch(:now, Time.now.utc)
        end

        def headers
          result = {
            'Content-Type' => CONTENT_TYPE,
            'X-Amz-Date' => amz_date,
            'X-Amz-Content-Sha256' => payload_hash,
            'Authorization' => authorization_header
          }
          result['X-Amz-Security-Token'] = session_token unless session_token.empty?
          result
        end

        private

        def authorization_header
          "#{ALGORITHM} Credential=#{@credentials[:access_key_id]}/#{scope}, " \
            "SignedHeaders=#{signed_headers.join(';')}, Signature=#{signature}"
        end

        def signature
          string_to_sign = [ALGORITHM, amz_date, scope, Digest::SHA256.hexdigest(canonical_request)].join("\n")
          OpenSSL::HMAC.hexdigest('SHA256', signing_key, string_to_sign)
        end

        def canonical_request
          canon_headers = signed_headers.map { |k| "#{k}:#{base_headers[k].to_s.strip.gsub(/\s+/, ' ')}\n" }.join
          [@method, AwsSigv4.canonical_uri(@uri.path), AwsSigv4.canonical_query(@uri.query),
           canon_headers, signed_headers.join(';'), payload_hash].join("\n")
        end

        def base_headers
          @base_headers ||= {
            'content-type' => CONTENT_TYPE,
            'host' => host_header,
            'x-amz-content-sha256' => payload_hash,
            'x-amz-date' => amz_date
          }.tap { |h| h['x-amz-security-token'] = session_token unless session_token.empty? }
        end

        def signed_headers = @signed_headers ||= base_headers.keys.sort
        def amz_date = @amz_date ||= @now.strftime('%Y%m%dT%H%M%SZ')
        def date_stamp = @date_stamp ||= @now.strftime('%Y%m%d')
        def payload_hash = @payload_hash ||= Digest::SHA256.hexdigest(@body)
        def scope = "#{date_stamp}/#{@region}/#{@service}/aws4_request"
        def session_token = @credentials[:session_token].to_s

        def host_header
          default_port = @uri.scheme == 'https' ? 443 : 80
          @uri.port == default_port ? @uri.host : "#{@uri.host}:#{@uri.port}"
        end

        def signing_key
          k_date = hmac("AWS4#{@credentials[:secret_access_key]}", date_stamp)
          k_region = hmac(k_date, @region)
          k_service = hmac(k_region, @service)
          hmac(k_service, 'aws4_request')
        end

        def hmac(key, data)
          OpenSSL::HMAC.digest('SHA256', key, data)
        end
      end
    end
  end
end
