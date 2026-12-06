// Pipeline Jenkins del Proyecto 08 — Chat de FAQ con IA (GTN-2026-2, equipo-8)
//
//   1. Lint de CloudFormation (cfn-lint)       -> falla con cualquier error
//   2. Tests de la app (pytest + JUnit)        -> falla si algún test falla
//   3. Build de la imagen + smoke test /health
//   4. Evaluación de calidad offline (reto extra) -> falla si < 8/10 o hay alucinaciones
//   5. Despliegue con CloudFormation (solo main o DESPLEGAR=true)
//   6. Actualización de la app en la EC2 por SSM (sin SSH)
//   7. Verificación post-despliegue: /health + evaluación en línea contra la instancia
//
// Requisitos del agente: python3 (con venv), docker, aws CLI v2, curl.
// Credenciales: las del AWS Academy Learner Lab son temporales, así que se
// guardan en Jenkins como tres "Secret text" y se actualizan en cada sesión:
//   aws-lab-access-key-id · aws-lab-secret-access-key · aws-lab-session-token
// Nunca se escriben en el repositorio.

pipeline {
  agent any

  options {
    timestamps()
    disableConcurrentBuilds()
    buildDiscarder(logRotator(numToKeepStr: '20'))
    timeout(time: 60, unit: 'MINUTES')
  }

  parameters {
    booleanParam(name: 'DESPLEGAR', defaultValue: false,
      description: 'Desplegar en AWS aunque la rama no sea main')
    string(name: 'STACK', defaultValue: 'gtn-equipo-8', description: 'Nombre del stack')
    string(name: 'NOMBRE_EQUIPO', defaultValue: 'equipo-8', description: 'Parámetro NombreEquipo')
    string(name: 'TOPE_GASTO_USD', defaultValue: '10', description: 'Parámetro TopeGastoUSD')
    string(name: 'RAMA_APP', defaultValue: 'main', description: 'Rama que se despliega en la EC2')
  }

  environment {
    AWS_DEFAULT_REGION = 'us-east-1'
    VENV = "${WORKSPACE}/.venv"
    IMAGEN = "gtn-app:${BUILD_NUMBER}"
  }

  stages {
    stage('Preparar entorno') {
      steps {
        sh '''
          python3 -m venv "$VENV"
          . "$VENV/bin/activate"
          pip install -q --upgrade pip
          pip install -q -r app/requirements.txt pytest cfn-lint
          cfn-lint --version
        '''
      }
    }

    stage('Lint CloudFormation') {
      steps {
        sh '. "$VENV/bin/activate" && cfn-lint iac/*.yaml'
      }
    }

    stage('Tests') {
      steps {
        sh '. "$VENV/bin/activate" && cd app && python -m pytest -q tests --junitxml=../reporte-tests.xml'
      }
      post {
        always { junit allowEmptyResults: true, testResults: 'reporte-tests.xml' }
      }
    }

    stage('Build + smoke test') {
      steps {
        sh '''
          docker build -t "$IMAGEN" app/
          docker rm -f "gtn-smoke-$BUILD_NUMBER" >/dev/null 2>&1 || true
          docker run -d --name "gtn-smoke-$BUILD_NUMBER" "$IMAGEN"
          for i in $(seq 1 20); do
            if docker exec "gtn-smoke-$BUILD_NUMBER" python -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://localhost:8000/health').status==200 else 1)"; then
              echo "smoke test OK"; exit 0
            fi
            sleep 1
          done
          docker logs "gtn-smoke-$BUILD_NUMBER"
          exit 1
        '''
      }
      post {
        always { sh 'docker rm -f "gtn-smoke-$BUILD_NUMBER" >/dev/null 2>&1 || true' }
      }
    }

    stage('Evaluación de calidad (offline)') {
      steps {
        sh '''
          . "$VENV/bin/activate"
          python app/eval/evaluar.py --json eval-offline.json --version "${GIT_COMMIT:-local}"
        '''
      }
      post {
        always { archiveArtifacts artifacts: 'eval-offline.json', allowEmptyArchive: true }
      }
    }

    stage('Desplegar en AWS') {
      when {
        anyOf {
          branch 'main'
          expression { return params.DESPLEGAR }
        }
      }
      steps {
        withCredentials([
          string(credentialsId: 'aws-lab-access-key-id', variable: 'AWS_ACCESS_KEY_ID'),
          string(credentialsId: 'aws-lab-secret-access-key', variable: 'AWS_SECRET_ACCESS_KEY'),
          string(credentialsId: 'aws-lab-session-token', variable: 'AWS_SESSION_TOKEN')
        ]) {
          sh '''
            aws sts get-caller-identity --query Account --output text
            aws cloudformation deploy \
              --template-file iac/main.yaml \
              --stack-name "$STACK" \
              --capabilities CAPABILITY_NAMED_IAM \
              --no-fail-on-empty-changeset \
              --parameter-overrides NombreEquipo="$NOMBRE_EQUIPO" NumeroProyecto=08 TopeGastoUSD="$TOPE_GASTO_USD"
          '''
        }
      }
    }

    stage('Actualizar app en la EC2 (SSM)') {
      when {
        anyOf {
          branch 'main'
          expression { return params.DESPLEGAR }
        }
      }
      steps {
        withCredentials([
          string(credentialsId: 'aws-lab-access-key-id', variable: 'AWS_ACCESS_KEY_ID'),
          string(credentialsId: 'aws-lab-secret-access-key', variable: 'AWS_SECRET_ACCESS_KEY'),
          string(credentialsId: 'aws-lab-session-token', variable: 'AWS_SESSION_TOKEN')
        ]) {
          sh '''
            ID=$(aws cloudformation describe-stacks --stack-name "$STACK" \
              --query "Stacks[0].Outputs[?OutputKey=='IdInstancia'].OutputValue" --output text)
            ESTADO=$(aws ec2 describe-instances --instance-ids "$ID" \
              --query 'Reservations[0].Instances[0].State.Name' --output text)
            if [ "$ESTADO" != "running" ]; then
              echo "La instancia está '$ESTADO': se omite la actualización (se aplicará al encenderla)."
              exit 0
            fi
            # Si la EC2 es nueva (primer arranque), el UserData sigue instalando Docker,
            # clonando el repo y descargando el modelo: se espera a que termine (máx. 20 min).
            CMD=$(aws ssm send-command --instance-ids "$ID" \
              --document-name AWS-RunShellScript \
              --timeout-seconds 1800 \
              --comment "jenkins build $BUILD_NUMBER" \
              --parameters 'executionTimeout=["1800"],commands=["set -e","for i in $(seq 1 120); do grep -q \\"GTN bootstrap terminado\\" /var/log/gtn-bootstrap.log 2>/dev/null && break; sleep 10; done","grep -q \\"GTN bootstrap terminado\\" /var/log/gtn-bootstrap.log","cd /opt/gtn/src","git fetch --depth 1 origin '"$RAMA_APP"'","git reset --hard FETCH_HEAD","cd app","docker compose up -d --build app","for i in $(seq 1 30); do curl -fsS http://localhost/health && exit 0; sleep 2; done; exit 1"]' \
              --query Command.CommandId --output text)
            # El waiter de la CLI se rinde a los ~100 s: se consulta el estado en un bucle propio.
            for i in $(seq 1 130); do
              ST=$(aws ssm get-command-invocation --command-id "$CMD" --instance-id "$ID" --query Status --output text 2>/dev/null || echo Pending)
              case "$ST" in Pending|InProgress|Delayed) sleep 15 ;; *) break ;; esac
            done
            aws ssm get-command-invocation --command-id "$CMD" --instance-id "$ID" \
              --query '[Status,StandardOutputContent,StandardErrorContent]' --output text
            test "$(aws ssm get-command-invocation --command-id "$CMD" --instance-id "$ID" --query Status --output text)" = "Success"
          '''
        }
      }
    }

    stage('Verificación post-despliegue') {
      when {
        anyOf {
          branch 'main'
          expression { return params.DESPLEGAR }
        }
      }
      steps {
        withCredentials([
          string(credentialsId: 'aws-lab-access-key-id', variable: 'AWS_ACCESS_KEY_ID'),
          string(credentialsId: 'aws-lab-secret-access-key', variable: 'AWS_SECRET_ACCESS_KEY'),
          string(credentialsId: 'aws-lab-session-token', variable: 'AWS_SESSION_TOKEN')
        ]) {
          sh '''
            . "$VENV/bin/activate"
            ID=$(aws cloudformation describe-stacks --stack-name "$STACK" \
              --query "Stacks[0].Outputs[?OutputKey=='IdInstancia'].OutputValue" --output text)
            IP=$(aws ec2 describe-instances --instance-ids "$ID" \
              --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
            if [ -z "$IP" ] || [ "$IP" = "None" ]; then
              echo "Instancia apagada: no hay verificación en línea."; exit 0
            fi
            echo "URL de la demo: http://$IP/"
            curl -fsS "http://$IP/health"
            python app/eval/evaluar.py --url "http://$IP" --json eval-en-linea.json --version "${GIT_COMMIT:-local}"
          '''
        }
      }
      post {
        always { archiveArtifacts artifacts: 'eval-en-linea.json', allowEmptyArchive: true }
      }
    }
  }

  post {
    always {
      sh 'docker image rm "$IMAGEN" >/dev/null 2>&1 || true'
    }
  }
}
